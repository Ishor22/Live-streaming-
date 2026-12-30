import { randomBytes } from 'node:crypto';
import { optionalUser } from '@/lib/auth';
import { one, query } from '@/lib/db';
import { HttpError, route } from '@/lib/http';
import { joinToken, publicUrl } from '@/lib/livekit';
import { mediaUrl } from '@/lib/media';
import { clientIp, rateLimit } from '@/lib/ratelimit';
import { getStream } from '@/lib/streams';

/** Subscribe-only viewer token. Guests are welcome. */
export const POST = route(async (req, { id }) => {
  const me = await optionalUser(req);
  await rateLimit(`token:${me?.id ?? clientIp(req)}`, 60, 60);
  const stream = await getStream(id);
  if (stream.status !== 'live') throw new HttpError(410, 'stream_ended', 'This live stream has ended');
  if (me && (await one('SELECT 1 FROM blocks WHERE blocker_id = $1 AND blocked_id = $2', [stream.host_id, me.id]))) {
    throw new HttpError(403, 'blocked', 'You cannot watch this stream');
  }
  await query('UPDATE streams SET total_views = total_views + 1 WHERE id = $1', [id]);
  const suffix = randomBytes(6).toString('hex');
  const identity = me ? `u:${me.id}:${suffix}` : `guest:${suffix}`;
  const metadata = me ? JSON.stringify({ userId: me.id, avatarUrl: mediaUrl(me.avatar_id) }) : '';
  return { url: publicUrl(), token: await joinToken(id, identity, me?.display_name ?? 'Guest', false, metadata) };
});
