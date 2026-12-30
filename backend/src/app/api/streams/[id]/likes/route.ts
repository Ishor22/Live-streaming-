import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { broadcast } from '@/lib/livekit';
import { rateLimit } from '@/lib/ratelimit';
import { getStream } from '@/lib/streams';

/** Hearts are batched by the app; one request may carry several taps. */
export const POST = route(async (req, { id }) => {
  const me = await requireUser(req);
  const { count } = await body(req, z.object({ count: z.number().int().min(1).max(30).default(1) }));
  await rateLimit(`like:${me.id}`, 30, 30);
  const stream = await getStream(id);
  if (stream.status !== 'live') throw new HttpError(410, 'stream_ended', 'This live stream has ended');
  await query(
    `INSERT INTO likes (stream_id, user_id, count) VALUES ($1, $2, $3)
     ON CONFLICT (stream_id, user_id) DO UPDATE SET count = likes.count + $3`, [id, me.id, count]);
  const row = await one('UPDATE streams SET like_count = like_count + $2 WHERE id = $1 RETURNING like_count', [id, count]);
  await broadcast(id, { type: 'likes', likeCount: row.like_count, userId: me.id });
  return { likeCount: row.like_count };
});
