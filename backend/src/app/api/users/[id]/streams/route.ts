import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { STREAM_SELECT, streamJson, type StreamRow } from '@/lib/streams';

export const GET = route(async (_req, { id }) => {
  const rows = await query<StreamRow>(
    `${STREAM_SELECT} WHERE s.host_id = $1 AND u.status = 'active' AND s.started_at IS NOT NULL
     ORDER BY s.started_at DESC LIMIT 50`, [id]);
  return { streams: rows.map(streamJson) };
});
