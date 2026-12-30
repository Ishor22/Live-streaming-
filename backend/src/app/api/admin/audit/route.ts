import { requireAdmin } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';

export const GET = route(async (req) => {
  await requireAdmin(req);
  return { entries: await query('SELECT * FROM admin_audit_log ORDER BY id DESC LIMIT 200') };
});
