import { requireAdmin } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';

export const GET = route(async (req) => {
  await requireAdmin(req);
  const status = req.nextUrl.searchParams.get('status') ?? 'open';
  const reports = await query(
    `SELECT r.id, r.reason, r.details, r.status, r.created_at, r.stream_id, r.comment_id,
            r.target_user_id, t.username AS target_username, p.username AS reporter_username,
            s.title AS stream_title, s.status AS stream_status, c.body AS comment_body
     FROM reports r
     LEFT JOIN users t ON t.id = r.target_user_id
     LEFT JOIN users p ON p.id = r.reporter_id
     LEFT JOIN streams s ON s.id = r.stream_id
     LEFT JOIN comments c ON c.id = r.comment_id
     WHERE r.status = $1 ORDER BY r.created_at DESC LIMIT 100`, [status]);
  return { reports };
});
