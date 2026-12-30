import { z } from 'zod';
import { sha256 } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { hashPassword } from '@/lib/password';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { email, password } from '@/lib/schemas';

export const POST = route(async (req) => {
  await rateLimit(`reset:${clientIp(req)}`, 20, 3600);
  const input = await body(req, z.object({ email, code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code'), password }));
  const row = await one<{ user_id: string; code_hash: string }>(
    `UPDATE password_resets p SET attempts = attempts + 1 FROM users u
     WHERE u.id = p.user_id AND lower(u.email) = $1 AND p.expires_at > now() AND p.attempts < 5
     RETURNING p.user_id, p.code_hash`, [input.email]);
  if (!row || row.code_hash !== sha256(input.code)) {
    throw new HttpError(400, 'bad_code', 'That code is wrong or has expired');
  }
  await query('UPDATE users SET password_hash = $2, updated_at = now() WHERE id = $1',
    [row.user_id, await hashPassword(input.password)]);
  await query('DELETE FROM password_resets WHERE user_id = $1', [row.user_id]);
  await query('DELETE FROM refresh_tokens WHERE user_id = $1', [row.user_id]);
});
