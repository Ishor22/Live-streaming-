import { z } from 'zod';
import { optionalUser, requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { broadcast } from '@/lib/livekit';
import { mediaUrl } from '@/lib/media';
import { rateLimit } from '@/lib/ratelimit';
import { getStream } from '@/lib/streams';

/** Readable by guests. `after` fetches only newer comments (used after reconnecting). */
export const GET = route(async (req, { id }) => {
  const me = await optionalUser(req);
  const after = Math.max(0, Math.floor(Number(req.nextUrl.searchParams.get('after')) || 0));
  const rows = await query(
    `SELECT c.id, c.body, c.created_at, u.id AS user_id, u.display_name, u.avatar_id
     FROM comments c JOIN users u ON u.id = c.user_id
     WHERE c.stream_id = $1 AND c.id > $2 AND c.deleted_at IS NULL AND u.status = 'active'
       AND NOT EXISTS (SELECT 1 FROM blocks b WHERE b.blocker_id = $3 AND b.blocked_id = u.id)
     ORDER BY c.id DESC LIMIT 100`, [id, after, me?.id ?? null]);
  return {
    comments: rows.reverse().map((r) => ({
      id: r.id, body: r.body, createdAt: r.created_at,
      user: { id: r.user_id, displayName: r.display_name, avatarUrl: mediaUrl(r.avatar_id) },
    })),
  };
});

export const POST = route(async (req, { id }) => {
  const me = await requireUser(req);
  const input = await body(req, z.object({ body: z.string().trim().min(1).max(300) }));
  await rateLimit(`comment:${me.id}`, 10, 10);
  const stream = await getStream(id);
  if (stream.status !== 'live') throw new HttpError(410, 'stream_ended', 'This live stream has ended');
  if (await one('SELECT 1 FROM blocks WHERE blocker_id = $1 AND blocked_id = $2', [stream.host_id, me.id])) {
    throw new HttpError(403, 'blocked', 'You cannot comment on this stream');
  }
  const row = await one(
    'INSERT INTO comments (stream_id, user_id, body) VALUES ($1, $2, $3) RETURNING id, created_at', [id, me.id, input.body]);
  const comment = {
    id: row.id, body: input.body, createdAt: row.created_at,
    user: { id: me.id, displayName: me.display_name, avatarUrl: mediaUrl(me.avatar_id) },
  };
  await broadcast(id, { type: 'comment', comment });
  return { comment };
});
