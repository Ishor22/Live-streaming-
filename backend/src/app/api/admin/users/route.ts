import { requireAdmin } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { likePattern } from '@/lib/users';

export const GET = route(async (req) => {
  await requireAdmin(req);
  const p = req.nextUrl.searchParams;
  const offset = Math.max(0, Math.floor(Number(p.get('offset')) || 0));
  const users = await query(
    `SELECT id, email, username, display_name, role, status, suspended_reason, created_at FROM users
     WHERE email ILIKE $1 OR username ILIKE $1 OR display_name ILIKE $1
     ORDER BY created_at DESC LIMIT 50 OFFSET $2`, [likePattern((p.get('q') ?? '').slice(0, 80)), offset]);
  return { users };
});
