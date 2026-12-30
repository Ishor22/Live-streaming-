import type { ParticipantInfo } from 'livekit-server-sdk';
import { one, query } from './db';
import { pushToUsers } from './fcm';
import { notFound } from './http';
import { broadcast, rooms } from './livekit';
import { deleteImage, mediaUrl } from './media';

/** How long a disconnected host has to come back before the stream is ended. */
export const hostGraceSeconds = () => Number(process.env.HOST_GRACE_SECONDS ?? 60);
const PENDING_SECONDS = 120;

export const hostIdentity = (userId: string) => `host:${userId}`;

export const STREAM_SELECT = `
  SELECT s.id, s.title, s.status, s.thumbnail_id, s.viewer_count, s.peak_viewers, s.total_views,
         s.like_count, s.created_at, s.started_at, s.ended_at, s.end_reason,
         u.id AS host_id, u.username, u.display_name, u.avatar_id
  FROM streams s JOIN users u ON u.id = s.host_id`;

export interface StreamRow {
  id: string; title: string; status: 'pending' | 'live' | 'ended'; thumbnail_id: string | null;
  viewer_count: number; peak_viewers: number; total_views: number; like_count: number;
  created_at: Date; started_at: Date | null; ended_at: Date | null; end_reason: string | null;
  host_id: string; username: string; display_name: string; avatar_id: string | null;
}

export const streamJson = (r: StreamRow) => ({
  id: r.id,
  title: r.title,
  status: r.status,
  thumbnailUrl: mediaUrl(r.thumbnail_id),
  viewerCount: r.viewer_count,
  peakViewers: r.peak_viewers,
  totalViews: r.total_views,
  likeCount: r.like_count,
  createdAt: r.created_at,
  startedAt: r.started_at,
  endedAt: r.ended_at,
  host: { id: r.host_id, username: r.username, displayName: r.display_name, avatarUrl: mediaUrl(r.avatar_id) },
});

export async function getStream(id: string): Promise<StreamRow> {
  const row = await one<StreamRow>(`${STREAM_SELECT} WHERE s.id = $1`, [id]);
  if (!row) throw notFound('This stream does not exist');
  return row;
}

export async function endStream(id: string, reason: 'host' | 'host_left' | 'admin' | 'expired' | 'replaced') {
  const row = await one<{ thumbnail_id: string | null }>(
    `UPDATE streams SET status = 'ended', ended_at = now(), end_reason = $2, viewer_count = 0
     WHERE id = $1 AND status <> 'ended' RETURNING thumbnail_id`,
    [id, reason],
  );
  if (!row) return false;
  await broadcast(id, { type: 'ended', reason });
  try {
    await rooms().deleteRoom(id); // disconnects everyone
  } catch {
    // already gone
  }
  await query(`DELETE FROM notifications WHERE stream_id = $1 AND read_at IS NULL`, [id]);
  await deleteImage(row.thumbnail_id);
  return true;
}

export const hostIsPublishing = (participants: ParticipantInfo[], hostId: string) =>
  participants.some((p) => p.identity === hostIdentity(hostId) && p.tracks.length > 0);

/** Flips a pending stream to live and tells followers. Safe to call more than once. */
export async function markLive(id: string) {
  const row = await one<{ host_id: string; title: string; display_name: string }>(
    `UPDATE streams s SET status = 'live', started_at = now(), host_missing_since = NULL
     FROM users u WHERE s.id = $1 AND s.status = 'pending' AND u.id = s.host_id
     RETURNING s.host_id, s.title, u.display_name`,
    [id],
  );
  if (!row) return null;
  // At most one go-live alert per follower per creator every 10 minutes.
  const notified = await query<{ user_id: string }>(
    `INSERT INTO notifications (user_id, actor_id, type, stream_id)
     SELECT f.follower_id, f.followee_id, 'live', $2 FROM follows f
     WHERE f.followee_id = $1 AND NOT EXISTS (
       SELECT 1 FROM notifications n WHERE n.user_id = f.follower_id AND n.actor_id = $1
         AND n.type = 'live' AND n.created_at > now() - interval '10 minutes')
     RETURNING user_id`,
    [row.host_id, id],
  );
  return () =>
    pushToUsers(notified.map((n) => n.user_id), `${row.display_name} is live`, row.title, {
      type: 'live',
      streamId: id,
    });
}

let lastReconcile = 0;

/**
 * Brings stored status and viewer counts in line with LiveKit. Webhooks do most of
 * this; reconciliation covers missed webhooks and crashed hosts.
 */
export async function reconcile(force = false) {
  const interval = Number(process.env.RECONCILE_INTERVAL_MS ?? 5000);
  if (!force && Date.now() - lastReconcile < interval) return;
  lastReconcile = Date.now();

  const active = await query<{ id: string; host_id: string; status: string; age: number; missing: number | null }>(
    `SELECT id, host_id, status, extract(epoch FROM now() - created_at)::float AS age,
            extract(epoch FROM now() - host_missing_since)::float AS missing
     FROM streams WHERE status <> 'ended' ORDER BY created_at LIMIT 100`,
  );
  if (active.length === 0) return;

  await Promise.all(
    active.map(async (s) => {
      try {
        let participants: ParticipantInfo[] = [];
        try {
          participants = await rooms().listParticipants(s.id);
        } catch (e) {
          if ((e as { status?: number }).status !== 404) return; // LiveKit unreachable: change nothing
        }
        if (s.status === 'pending') {
          if (hostIsPublishing(participants, s.host_id)) await (await markLive(s.id))?.();
          else if (s.age > PENDING_SECONDS) await endStream(s.id, 'expired');
          return;
        }
        const viewers = participants.filter((p) => p.identity !== hostIdentity(s.host_id)).length;
        const present = participants.some((p) => p.identity === hostIdentity(s.host_id));
        if (!present && s.missing !== null && s.missing >= hostGraceSeconds()) {
          await endStream(s.id, 'host_left');
          return;
        }
        await query(
          `UPDATE streams SET viewer_count = $2, peak_viewers = GREATEST(peak_viewers, $2),
             host_missing_since = CASE WHEN $3 THEN NULL ELSE COALESCE(host_missing_since, now()) END
           WHERE id = $1 AND status = 'live'`,
          [s.id, viewers, present],
        );
      } catch (e) {
        console.warn('reconcile failed for', s.id, (e as Error).message);
      }
    }),
  );
}

export const hashtags = (title: string) =>
  [...new Set([...title.matchAll(/#([\p{L}\p{N}_]{1,30})/gu)].map((m) => m[1].toLowerCase()))].slice(0, 8);
