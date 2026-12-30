import { z } from 'zod';
import { issueTokens, requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { hashPassword, verifyPassword } from '@/lib/password';
import { rateLimit } from '@/lib/ratelimit';
import { password } from '@/lib/schemas';

export const POST = route(async (req) => {
  const me = await requireUser(req);
  await rateLimit(`change-password:${me.id}`, 10, 3600);
  const input = await body(req, z.object({ currentPassword: z.string().max(128), password }));
  const row = await one('SELECT password_hash FROM users WHERE id = $1', [me.id]);
  if (!(await verifyPassword(input.currentPassword, row.password_hash))) {
    throw new HttpError(400, 'bad_password', 'Current password is wrong');
  }
  await query('UPDATE users SET password_hash = $2, updated_at = now() WHERE id = $1',
    [me.id, await hashPassword(input.password)]);
  await query('DELETE FROM refresh_tokens WHERE user_id = $1', [me.id]); // signs out other devices
  return issueTokens(me.id);
});
