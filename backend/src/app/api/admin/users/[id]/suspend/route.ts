import { z } from 'zod';
import { audit } from '@/lib/admin';
import { requireAdmin } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, notFound, route } from '@/lib/http';
import { rooms } from '@/lib/livekit';
import { endStream } from '@/lib/streams';

export const PUT = route(async (req, { id }) => {
  const admin = await requireAdmin(req);
  const { reason } = await body(req, z.object({ reason: z.string().trim().min(1).max(300) }));
  const user = await one('SELECT role FROM users WHERE id = $1', [id]);
  if (!user) throw notFound();
  if (user.role === 'admin') throw new HttpError(400, 'invalid_input', 'Admins cannot be suspended here');
  await query(`UPDATE users SET status = 'suspended', suspended_reason = $2 WHERE id = $1`, [id, reason]);
  await query('DELETE FROM refresh_tokens WHERE user_id = $1', [id]);
  await query('DELETE FROM device_tokens WHERE user_id = $1', [id]);
  const own = await one<{ id: string }>(`SELECT id FROM streams WHERE host_id = $1 AND status <> 'ended'`, [id]);
  if (own) await endStream(own.id, 'admin');
  // Also remove them from any room they are watching.
  const live = await query<{ id: string }>(`SELECT id FROM streams WHERE status = 'live' LIMIT 100`);
  await Promise.all(live.map(async (s) => {
    const participants = await rooms().listParticipants(s.id).catch(() => []);
    for (const p of participants.filter((p) => p.identity.startsWith(`u:${id}:`))) {
      await rooms().removeParticipant(s.id, p.identity).catch(() => {});
    }
  }));
  await audit(admin.id, 'suspend_user', id, { reason });
});

export const DELETE = route(async (req, { id }) => {
  const admin = await requireAdmin(req);
  await query(`UPDATE users SET status = 'active', suspended_reason = NULL WHERE id = $1`, [id]);
  await audit(admin.id, 'unsuspend_user', id);
});
