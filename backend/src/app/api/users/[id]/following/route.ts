import { optionalUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { USER_SELECT, userJson, type UserRow } from '@/lib/users';

export const GET = route(async (req, { id }) => {
  const me = await optionalUser(req);
  const rows = await query<UserRow>(
    `${USER_SELECT} JOIN follows f ON f.followee_id = u.id AND f.follower_id = $2
     WHERE u.status = 'active' ORDER BY f.created_at DESC LIMIT 200`, [me?.id ?? null, id]);
  return { users: rows.map(userJson) };
});
