import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { STREAM_SELECT, streamJson, type StreamRow } from '@/lib/streams';

export const GET = route(async (req) => {
  const me = await requireUser(req);
  const rows = await query<StreamRow>(
    `${STREAM_SELECT} JOIN likes l ON l.stream_id = s.id AND l.user_id = $1
     WHERE u.status = 'active' ORDER BY l.created_at DESC LIMIT 100`, [me.id]);
  return { streams: rows.map(streamJson) };
});
