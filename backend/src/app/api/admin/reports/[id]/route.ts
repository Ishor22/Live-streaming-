import { z } from 'zod';
import { audit } from '@/lib/admin';
import { requireAdmin } from '@/lib/auth';
import { query } from '@/lib/db';
import { body, notFound, route } from '@/lib/http';

export const PATCH = route(async (req, { id }) => {
  const admin = await requireAdmin(req);
  const { status } = await body(req, z.object({ status: z.enum(['resolved', 'dismissed', 'open']) }));
  const rows = await query(
    'UPDATE reports SET status = $2, resolved_by = $3, resolved_at = now() WHERE id = $1 RETURNING id', [id, status, admin.id]);
  if (!rows.length) throw notFound();
  await audit(admin.id, `report_${status}`, id);
});
