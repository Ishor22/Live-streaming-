import { randomInt } from 'node:crypto';
import { z } from 'zod';
import { sha256 } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { emailConfigured, sendEmail } from '@/lib/email';
import { background, body, HttpError, route } from '@/lib/http';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { email } from '@/lib/schemas';

export const POST = route(async (req) => {
  const input = await body(req, z.object({ email }));
  await rateLimit(`forgot-ip:${clientIp(req)}`, 10, 3600);
  await rateLimit(`forgot:${input.email}`, 3, 3600);
  if (!emailConfigured()) throw new HttpError(503, 'email_unavailable', 'Password reset email is not set up yet');
  const user = await one<{ id: string }>('SELECT id FROM users WHERE lower(email) = $1', [input.email]);
  if (user) {
    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    await query(
      `INSERT INTO password_resets (user_id, code_hash, expires_at) VALUES ($1, $2, now() + interval '15 minutes')
       ON CONFLICT (user_id) DO UPDATE SET code_hash = $2, attempts = 0, expires_at = now() + interval '15 minutes'`,
      [user.id, sha256(code)]);
    background(() => sendEmail(input.email, 'Your LiveStream reset code',
      `Your password reset code is ${code}. It expires in 15 minutes.\n\nIf you did not ask for this, ignore this email.`));
  }
  // Same answer whether or not the account exists.
  return { ok: true };
});
