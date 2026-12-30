import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { STREAM_SELECT, streamJson, type StreamRow } from '@/lib/streams';

export const GET = route(async (req) => {
  const me = await requireUser(req);
  const rows = await query<StreamRow>(
    `${STREAM_SELECT} WHERE s.host_id = $1 AND s.started_at IS NOT NULL ORDER BY s.started_at DESC LIMIT 100`, [me.id]);
  return { streams: rows.map(streamJson) };
});
