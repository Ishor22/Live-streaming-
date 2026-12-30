import { z } from 'zod';
import { sha256 } from '@/lib/auth';
import { query } from '@/lib/db';
import { body, route } from '@/lib/http';

export const POST = route(async (req) => {
  const input = await body(req, z.object({ refreshToken: z.string().max(200), deviceToken: z.string().max(400).optional() }));
  const ended = await query<{ user_id: string }>(
    `DELETE FROM refresh_tokens WHERE family_id IN
       (SELECT family_id FROM refresh_tokens WHERE token_hash = $1) RETURNING user_id`, [sha256(input.refreshToken)]);
  if (input.deviceToken && ended.length) {
    await query('DELETE FROM device_tokens WHERE token = $1 AND user_id = $2', [input.deviceToken, ended[0].user_id]);
  }
});
