import { requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { HttpError, notFound, route } from '@/lib/http';
import { broadcast } from '@/lib/livekit';

/** Authors, the stream's host and admins can remove a comment. */
export const DELETE = route(async (req, { id }) => {
  const me = await requireUser(req);
  const row = await one(
    `SELECT c.user_id, c.stream_id, s.host_id FROM comments c JOIN streams s ON s.id = c.stream_id WHERE c.id = $1`, [id]);
  if (!row) throw notFound();
  if (row.user_id !== me.id && row.host_id !== me.id && me.role !== 'admin') {
    throw new HttpError(403, 'forbidden', 'You cannot remove this comment');
  }
  await query('UPDATE comments SET deleted_at = now() WHERE id = $1', [id]);
  await broadcast(row.stream_id, { type: 'comment_deleted', id: Number(id) });
}, { idPattern: /^\d{1,15}$/ });
