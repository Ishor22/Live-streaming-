import { one } from '@/lib/db';
import { notFound, route } from '@/lib/http';

export const GET = route(async (_req, { id }) => {
  const row = await one<{ content_type: string; data: Buffer }>('SELECT content_type, data FROM media WHERE id = $1', [id]);
  if (!row) throw notFound();
  return new Response(new Uint8Array(row.data), {
    headers: {
      'Content-Type': row.content_type,
      'X-Content-Type-Options': 'nosniff',
      // Each upload gets a new id, so the bytes behind a URL never change.
      'Cache-Control': 'public, max-age=86400, immutable',
    },
  });
});
