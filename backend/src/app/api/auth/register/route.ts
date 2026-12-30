import { z } from 'zod';
import { issueTokens } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { saveImage } from '@/lib/media';
import { hashPassword } from '@/lib/password';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { displayName, email, imageBase64, password, username } from '@/lib/schemas';
import { getMe } from '@/lib/users';

const schema = z.object({ email, password, username, displayName, avatar: imageBase64.optional() });

export const POST = route(async (req) => {
  await rateLimit(`register:${clientIp(req)}`, 10, 3600);
  const input = await body(req, schema);
  let id: string;
  try {
    id = (await one<{ id: string }>(
      'INSERT INTO users (email, username, display_name, password_hash) VALUES ($1, $2, $3, $4) RETURNING id',
      [input.email, input.username, input.displayName, await hashPassword(input.password)],
    ))!.id;
  } catch (e) {
    const constraint = (e as { constraint?: string }).constraint;
    if (constraint === 'users_email_key') throw new HttpError(409, 'email_taken', 'That email is already registered');
    if (constraint === 'users_username_key') throw new HttpError(409, 'username_taken', 'That username is taken');
    throw e;
  }
  if (input.avatar) {
    // A bad photo must not undo the registration.
    try {
      await query('UPDATE users SET avatar_id = $2 WHERE id = $1', [id, await saveImage(id, 'avatar', input.avatar)]);
    } catch (e) {
      console.warn('avatar rejected at registration', (e as Error).message);
    }
  }
  return { ...(await issueTokens(id)), user: await getMe(id) };
});
