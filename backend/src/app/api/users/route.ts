import { optionalUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { likePattern, USER_SELECT, userJson, type UserRow } from '@/lib/users';

/** Public creator search. */
export const GET = route(async (req) => {
  const me = await optionalUser(req);
  await rateLimit(`search:${clientIp(req)}`, 120, 60);
  const q = (req.nextUrl.searchParams.get('q') ?? '').trim().replace(/^@/, '').slice(0, 50);
  const rows = await query<UserRow>(
    `${USER_SELECT}
     WHERE u.status = 'active' AND u.id IS DISTINCT FROM $1
       AND (u.username ILIKE $2 OR u.display_name ILIKE $2)
       AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker_id = $1 AND b.blocked_id = u.id)
                                                 OR (b.blocker_id = u.id AND b.blocked_id = $1))
     ORDER BY followers DESC, u.created_at LIMIT 50`,
    [me?.id ?? null, likePattern(q)]);
  return { users: rows.map(userJson) };
});
