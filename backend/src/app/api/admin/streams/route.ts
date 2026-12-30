import { requireAdmin } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { reconcile, STREAM_SELECT, streamJson, type StreamRow } from '@/lib/streams';

export const GET = route(async (req) => {
  await requireAdmin(req);
  await reconcile(true);
  const status = req.nextUrl.searchParams.get('status') ?? 'live';
  const rows = await query<StreamRow>(`${STREAM_SELECT} WHERE s.status = $1 ORDER BY s.created_at DESC LIMIT 100`, [status]);
  return { streams: rows.map((r) => ({ ...streamJson(r), endReason: r.end_reason })) };
});
