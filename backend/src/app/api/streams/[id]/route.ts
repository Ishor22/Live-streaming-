import { optionalUser } from '@/lib/auth';
import { one } from '@/lib/db';
import { route } from '@/lib/http';
import { getStream, reconcile, streamJson } from '@/lib/streams';

export const GET = route(async (req, { id }) => {
  const me = await optionalUser(req);
  await reconcile();
  const stream = await getStream(id);
  const flags = me && (await one(
    `SELECT EXISTS (SELECT 1 FROM follows WHERE follower_id = $1 AND followee_id = $2) AS following,
            EXISTS (SELECT 1 FROM likes WHERE user_id = $1 AND stream_id = $3) AS liked`,
    [me.id, stream.host_id, id]));
  return { stream: streamJson(stream), isFollowing: flags?.following ?? false, liked: flags?.liked ?? false };
});
