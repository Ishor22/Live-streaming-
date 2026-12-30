import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';
import { verifyPassword } from '@/lib/password';
import { rateLimit } from '@/lib/ratelimit';
import { displayName, username } from '@/lib/schemas';
import { endStream } from '@/lib/streams';
import { getMe } from '@/lib/users';

export const GET = route(async (req) => getMe((await requireUser(req)).id));

export const PATCH = route(async (req) => {
  const me = await requireUser(req);
  const input = await body(req, z.object({ displayName: displayName.optional(), username: username.optional() }));
  try {
    await query(
      `UPDATE users SET display_name = COALESCE($2, display_name), username = COALESCE($3, username), updated_at = now()
       WHERE id = $1`, [me.id, input.displayName ?? null, input.username ?? null]);
  } catch (e) {
    if ((e as { constraint?: string }).constraint === 'users_username_key') {
      throw new HttpError(409, 'username_taken', 'That username is taken');
    }
    throw e;
  }
  return getMe(me.id);
});

/** Permanent account deletion (required by Google Play). */
export const DELETE = route(async (req) => {
  const me = await requireUser(req);
  await rateLimit(`delete-account:${me.id}`, 10, 3600);
  const input = await body(req, z.object({ password: z.string().max(128) }));
  const row = await one('SELECT password_hash FROM users WHERE id = $1', [me.id]);
  if (!(await verifyPassword(input.password, row.password_hash))) {
    throw new HttpError(400, 'bad_password', 'Password is wrong');
  }
  const active = await one<{ id: string }>(`SELECT id FROM streams WHERE host_id = $1 AND status <> 'ended'`, [me.id]);
  if (active) await endStream(active.id, 'host');
  await query('DELETE FROM users WHERE id = $1', [me.id]);
});
