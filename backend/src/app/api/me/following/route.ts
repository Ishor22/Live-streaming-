import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { reconcile } from '@/lib/streams';
import { USER_SELECT, userJson, type UserRow } from '@/lib/users';

export const GET = route(async (req) => {
  const me = await requireUser(req);
  await reconcile();
  const rows = await query<UserRow>(
    `SELECT * FROM (${USER_SELECT} JOIN follows f ON f.followee_id = u.id AND f.follower_id = $1
       WHERE u.status = 'active') t
     ORDER BY (live_stream_id IS NULL), lower(display_name) LIMIT 200`, [me.id]);
  return { users: rows.map(userJson) };
});
