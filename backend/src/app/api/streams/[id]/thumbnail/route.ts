import { z } from 'zod';
import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { body, HttpError, notFound, route } from '@/lib/http';
import { deleteImage, saveImage } from '@/lib/media';
import { rateLimit } from '@/lib/ratelimit';
import { imageBase64 } from '@/lib/schemas';
import { getStream } from '@/lib/streams';

export const PUT = route(async (req, { id }) => {
  const me = await requireUser(req);
  await rateLimit(`thumbnail:${me.id}`, 60, 3600);
  const stream = await getStream(id);
  if (stream.host_id !== me.id) throw notFound();
  if (stream.status === 'ended') throw new HttpError(410, 'stream_ended', 'This live stream has ended');
  const { image } = await body(req, z.object({ image: imageBase64 }));
  const mediaId = await saveImage(me.id, 'thumbnail', image);
  await query('UPDATE streams SET thumbnail_id = $2 WHERE id = $1', [id, mediaId]);
  await deleteImage(stream.thumbnail_id);
});
