import { requireUser } from '@/lib/auth';
import { background, HttpError, notFound, route } from '@/lib/http';
import { rooms } from '@/lib/livekit';
import { getStream, hostIsPublishing, markLive, streamJson } from '@/lib/streams';

/** Called by the host after publishing. Verified against LiveKit, not trusted. */
export const POST = route(async (req, { id }) => {
  const me = await requireUser(req);
  const stream = await getStream(id);
  if (stream.host_id !== me.id) throw notFound();
  if (stream.status === 'ended') throw new HttpError(410, 'stream_ended', 'This live stream has ended');
  if (stream.status === 'pending') {
    // LiveKit can take a moment to register a track that was only just published.
    let publishing = false;
    for (let attempt = 0; attempt < 8 && !publishing; attempt++) {
      if (attempt) await new Promise((resolve) => setTimeout(resolve, 250));
      publishing = hostIsPublishing(await rooms().listParticipants(id).catch(() => []), me.id);
    }
    if (!publishing) {
      throw new HttpError(409, 'not_publishing', 'Your video is not reaching the server yet');
    }
    const notify = await markLive(id);
    if (notify) background(notify);
  }
  return { stream: streamJson(await getStream(id)) };
});
