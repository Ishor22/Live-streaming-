import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { reconcile } from '@/lib/streams';
import { likePattern } from '@/lib/users';

/** Hashtags used in the titles of streams that are live now. */
export const GET = route(async (req) => {
  await reconcile();
  const q = (req.nextUrl.searchParams.get('q') ?? '').replace(/^#/, '').toLowerCase().slice(0, 30);
  const rows = await query(
    `SELECT h.tag, count(*)::int AS streams FROM stream_hashtags h
     JOIN streams s ON s.id = h.stream_id AND s.status = 'live'
     WHERE h.tag LIKE $1 GROUP BY h.tag ORDER BY streams DESC, h.tag LIMIT 50`, [likePattern(q)]);
  return { hashtags: rows };
});
