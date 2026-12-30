import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { HttpError, route } from '@/lib/http';
import { getUser } from '@/lib/users';

export const PUT = route(async (req, { id }) => {
  const me = await requireUser(req);
  if (id === me.id) throw new HttpError(400, 'invalid_input', 'You cannot block yourself');
  await getUser(id, me.id);
  await query('INSERT INTO blocks (blocker_id, blocked_id) VALUES ($1, $2) ON CONFLICT DO NOTHING', [me.id, id]);
  await query(
    'DELETE FROM follows WHERE (follower_id = $1 AND followee_id = $2) OR (follower_id = $2 AND followee_id = $1)', [me.id, id]);
  return getUser(id, me.id);
});

export const DELETE = route(async (req, { id }) => {
  const me = await requireUser(req);
  await query('DELETE FROM blocks WHERE blocker_id = $1 AND blocked_id = $2', [me.id, id]);
  return getUser(id, me.id);
});
