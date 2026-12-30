import { one, query } from './db';
import { HttpError } from './http';

const MAX_BYTES = 300_000;

/** Accepts only small JPEG or PNG images, checked by their magic bytes. */
export async function saveImage(ownerId: string, kind: 'avatar' | 'thumbnail', base64: string) {
  const data = Buffer.from(base64, 'base64');
  const jpeg = data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff;
  const png = data.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
  if (!jpeg && !png) throw new HttpError(400, 'invalid_image', 'Image must be a JPEG or PNG');
  if (data.length > MAX_BYTES) throw new HttpError(413, 'too_large', 'Image is too large');
  const row = await one<{ id: string }>(
    'INSERT INTO media (owner_id, kind, content_type, data) VALUES ($1, $2, $3, $4) RETURNING id',
    [ownerId, kind, jpeg ? 'image/jpeg' : 'image/png', data],
  );
  return row!.id;
}

export const deleteImage = (id: string | null | undefined) =>
  id ? query('DELETE FROM media WHERE id = $1', [id]) : Promise.resolve([]);

export const mediaUrl = (id: string | null) => (id ? `/api/media/${id}` : null);
