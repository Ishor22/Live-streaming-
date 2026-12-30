import { z } from 'zod';
import { issueTokens, sha256 } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { body, HttpError, route } from '@/lib/http';

export const POST = route(async (req) => {
  const { refreshToken } = await body(req, z.object({ refreshToken: z.string().min(20).max(200) }));
  const hash = sha256(refreshToken);
  const expired = new HttpError(401, 'session_expired', 'Please sign in again');
  const used = await one<{ user_id: string; family_id: string }>(
    `UPDATE refresh_tokens SET used_at = now()
     WHERE token_hash = $1 AND used_at IS NULL AND expires_at > now() RETURNING user_id, family_id`, [hash]);
  if (!used) {
    // Reuse of a rotated token means it leaked: end that whole session family.
    // A short window tolerates a client retrying after a dropped response.
    await query(
      `DELETE FROM refresh_tokens WHERE family_id IN
         (SELECT family_id FROM refresh_tokens WHERE token_hash = $1 AND used_at < now() - interval '30 seconds')`,
      [hash]);
    throw expired;
  }
  const active = await one('SELECT 1 FROM users WHERE id = $1 AND status = $2', [used.user_id, 'active']);
  if (!active) throw expired;
  return issueTokens(used.user_id, used.family_id);
});
