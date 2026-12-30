import { one, query } from '@/lib/db';
import { background, HttpError, route } from '@/lib/http';
import { webhooks } from '@/lib/livekit';
import { endStream, hostIdentity, markLive, reconcile } from '@/lib/streams';

/** Signed by LiveKit with the API secret; unsigned calls are rejected. */
export const POST = route(async (req) => {
  const raw = await req.text();
  const event = await webhooks()
    .receive(raw, req.headers.get('authorization') ?? undefined)
    .catch(() => {
      throw new HttpError(401, 'bad_signature', 'Invalid webhook signature');
    });
  const id = event.room?.name;
  if (!id || !/^[0-9a-f-]{36}$/i.test(id)) return;
  const stream = await one<{ host_id: string }>('SELECT host_id FROM streams WHERE id = $1', [id]);
  if (!stream) return;
  const isHost = event.participant?.identity === hostIdentity(stream.host_id);

  if (event.event === 'track_published' && isHost) {
    const notify = await markLive(id);
    if (notify) background(notify);
    await query('UPDATE streams SET host_missing_since = NULL WHERE id = $1', [id]);
  } else if (event.event === 'participant_left' && isHost) {
    // Give the host time to reconnect; reconciliation ends it afterwards.
    await query(`UPDATE streams SET host_missing_since = COALESCE(host_missing_since, now()) WHERE id = $1 AND status = 'live'`, [id]);
  } else if (event.event === 'room_finished') {
    await endStream(id, 'host_left');
  } else if (event.event === 'participant_joined' || event.event === 'participant_left') {
    background(() => reconcile(true));
  }
});
