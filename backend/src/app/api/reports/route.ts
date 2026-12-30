import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, notFound, route } from '@/lib/http';
import { rateLimit } from '@/lib/ratelimit';

const uuid = z.uuid();
const schema = z.object({
  userId: uuid.optional(),
  streamId: uuid.optional(),
  commentId: z.number().int().positive().optional(),
  reason: z.enum(['spam', 'harassment', 'nudity', 'violence', 'hate', 'underage', 'other']),
  details: z.string().trim().max(500).optional(),
});

export const POST = route(async (req) => {
  const me = await requireUser(req);
  await rateLimit(`report:${me.id}`, 20, 3600);
  const input = await body(req, schema);
  let target = input.userId ?? null;
  let streamId = input.streamId ?? null;
  if (input.commentId) {
    const c = await one('SELECT user_id, stream_id FROM comments WHERE id = $1', [input.commentId]);
    if (!c) throw notFound();
    target = c.user_id;
    streamId = c.stream_id;
  } else if (streamId) {
    const s = await one('SELECT host_id FROM streams WHERE id = $1', [streamId]);
    if (!s) throw notFound();
    target = s.host_id;
  } else if (!target || !(await one('SELECT 1 FROM users WHERE id = $1', [target]))) {
    throw new HttpError(400, 'invalid_input', 'Nothing to report');
  }
  await query(
    'INSERT INTO reports (reporter_id, target_user_id, stream_id, comment_id, reason, details) VALUES ($1, $2, $3, $4, $5, $6)',
    [me.id, target, streamId, input.commentId ?? null, input.reason, input.details ?? null]);
});
