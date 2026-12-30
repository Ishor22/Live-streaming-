import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { body, route } from '@/lib/http';

export const POST = route(async (req) => {
  const me = await requireUser(req);
  const { token } = await body(req, z.object({ token: z.string().min(10).max(400) }));
  await query(
    `INSERT INTO device_tokens (token, user_id) VALUES ($1, $2)
     ON CONFLICT (token) DO UPDATE SET user_id = $2, updated_at = now()`, [token, me.id]);
});
