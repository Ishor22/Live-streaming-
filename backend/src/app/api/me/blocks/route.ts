import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { USER_SELECT, userJson, type UserRow } from '@/lib/users';

export const GET = route(async (req) => {
  const me = await requireUser(req);
  const rows = await query<UserRow>(
    `${USER_SELECT} JOIN blocks b ON b.blocked_id = u.id AND b.blocker_id = $1 ORDER BY b.created_at DESC`, [me.id]);
  return { users: rows.map(userJson) };
});
