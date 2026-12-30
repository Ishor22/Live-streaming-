import { z } from 'zod';
import { issueTokens } from '@/lib/auth';
import { one } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { hashPassword, verifyPassword } from '@/lib/password';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { email } from '@/lib/schemas';
import { getMe } from '@/lib/users';

const schema = z.object({ email, password: z.string().min(1).max(128) });
let decoy: Promise<string> | undefined;

export const POST = route(async (req) => {
  const input = await body(req, schema);
  await rateLimit(`login-ip:${clientIp(req)}`, 30, 900);
  await rateLimit(`login:${input.email}`, 10, 900);
  const user = await one<{ id: string; password_hash: string; status: string }>(
    'SELECT id, password_hash, status FROM users WHERE lower(email) = $1', [input.email]);
  // Hash even for unknown emails so response time does not reveal which exist.
  const ok = await verifyPassword(input.password, user?.password_hash ?? (await (decoy ??= hashPassword('x'))));
  if (!user || !ok) throw new HttpError(401, 'bad_credentials', 'Wrong email or password');
  if (user.status !== 'active') throw new HttpError(403, 'suspended', 'This account is suspended');
  return { ...(await issueTokens(user.id)), user: await getMe(user.id) };
});
