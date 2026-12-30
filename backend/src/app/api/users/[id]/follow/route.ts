import { requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { background, HttpError, route } from '@/lib/http';
import { pushToUsers } from '@/lib/fcm';
import { rateLimit } from '@/lib/ratelimit';
import { getUser } from '@/lib/users';

export const PUT = route(async (req, { id }) => {
  const me = await requireUser(req);
  await rateLimit(`follow:${me.id}`, 120, 3600);
  if (id === me.id) throw new HttpError(400, 'invalid_input', 'You cannot follow yourself');
  await getUser(id, me.id); // 404 for unknown or suspended users
  const blocked = await one(
    `SELECT 1 FROM blocks WHERE (blocker_id = $1 AND blocked_id = $2) OR (blocker_id = $2 AND blocked_id = $1)`, [me.id, id]);
  if (blocked) throw new HttpError(403, 'blocked', 'You cannot follow this user');
  const created = await query(
    'INSERT INTO follows (follower_id, followee_id) VALUES ($1, $2) ON CONFLICT DO NOTHING RETURNING 1', [me.id, id]);
  if (created.length) {
    const fresh = await query(
      `INSERT INTO notifications (user_id, actor_id, type)
       SELECT $1::uuid, $2::uuid, 'follow' WHERE NOT EXISTS (SELECT 1 FROM notifications
         WHERE user_id = $1 AND actor_id = $2 AND type = 'follow' AND created_at > now() - interval '1 day')
       RETURNING id`, [id, me.id]);
    if (fresh.length) {
      background(() => pushToUsers([id], 'New follower', `${me.display_name} started following you`, { type: 'follow', userId: me.id }));
    }
  }
  return getUser(id, me.id);
});

export const DELETE = route(async (req, { id }) => {
  const me = await requireUser(req);
  await query('DELETE FROM follows WHERE follower_id = $1 AND followee_id = $2', [me.id, id]);
  return getUser(id, me.id);
});
