import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { body, route } from '@/lib/http';
import { deleteImage, saveImage } from '@/lib/media';
import { rateLimit } from '@/lib/ratelimit';
import { imageBase64 } from '@/lib/schemas';
import { getMe } from '@/lib/users';

export const PUT = route(async (req) => {
  const me = await requireUser(req);
  await rateLimit(`avatar:${me.id}`, 20, 3600);
  const { image } = await body(req, z.object({ image: imageBase64 }));
  const id = await saveImage(me.id, 'avatar', image);
  await query('UPDATE users SET avatar_id = $2, updated_at = now() WHERE id = $1', [me.id, id]);
  await deleteImage(me.avatar_id);
  return getMe(me.id);
});
