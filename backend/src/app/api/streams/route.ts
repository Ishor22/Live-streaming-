import { z } from 'zod';
import { optionalUser, requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { joinToken, publicUrl, rooms } from '@/lib/livekit';
import { rateLimit } from '@/lib/ratelimit';
import {
  endStream, getStream, hashtags, hostIdentity, reconcile, STREAM_SELECT, streamJson, type StreamRow,
} from '@/lib/streams';
import { likePattern } from '@/lib/users';

/** Live broadcasts, optionally filtered by text or hashtag. Open to guests. */
export const GET = route(async (req) => {
  const me = await optionalUser(req);
  await reconcile();
  const q = (req.nextUrl.searchParams.get('q') ?? '').trim().slice(0, 80);
  const tag = (req.nextUrl.searchParams.get('tag') ?? '').replace(/^#/, '').toLowerCase().slice(0, 30);
  const rows = await query<StreamRow>(
    `${STREAM_SELECT}
     WHERE s.status = 'live' AND u.status = 'active'
       AND (s.title ILIKE $1 OR u.username ILIKE $1 OR u.display_name ILIKE $1)
       AND ($2 = '' OR EXISTS (SELECT 1 FROM stream_hashtags h WHERE h.stream_id = s.id AND h.tag = $2))
       AND NOT EXISTS (SELECT 1 FROM blocks b WHERE b.blocker_id = $3 AND b.blocked_id = u.id)
     ORDER BY s.viewer_count DESC, s.started_at DESC LIMIT 100`,
    [likePattern(q), tag, me?.id ?? null]);
  return { streams: rows.map(streamJson) };
});

/** Creates a broadcast. It becomes live once the host's tracks are published. */
export const POST = route(async (req) => {
  const me = await requireUser(req);
  await rateLimit(`go-live:${me.id}`, 20, 3600);
  const { title } = await body(req, z.object({ title: z.string().trim().min(1, 'Enter a title').max(80) }));

  // A leftover stream (app crash, second device) is replaced.
  const old = await one<{ id: string }>(`SELECT id FROM streams WHERE host_id = $1 AND status <> 'ended'`, [me.id]);
  if (old) await endStream(old.id, 'replaced');

  let id: string;
  try {
    id = (await one<{ id: string }>('INSERT INTO streams (host_id, title) VALUES ($1, $2) RETURNING id', [me.id, title]))!.id;
  } catch (e) {
    if ((e as { constraint?: string }).constraint === 'streams_one_active_per_host') {
      throw new HttpError(409, 'already_live', 'You are already starting a broadcast');
    }
    throw e;
  }
  for (const tag of hashtags(title)) {
    await query('INSERT INTO stream_hashtags (stream_id, tag) VALUES ($1, $2) ON CONFLICT DO NOTHING', [id, tag]);
  }
  try {
    await rooms().createRoom({ name: id, emptyTimeout: 120, departureTimeout: 90 });
  } catch (e) {
    console.error('createRoom failed', e);
    await query('DELETE FROM streams WHERE id = $1', [id]);
    throw new HttpError(502, 'livekit_unavailable', 'The video service is unavailable. Please try again.');
  }
  return {
    stream: streamJson(await getStream(id)),
    url: publicUrl(),
    token: await joinToken(id, hostIdentity(me.id), me.display_name, true),
  };
});
