import { AccessToken, DataPacket_Kind, RoomServiceClient, TrackSource, WebhookReceiver } from 'livekit-server-sdk';
import { required } from './env';

/** The URL handed to apps (wss://...). The API secret never leaves the server. */
export const publicUrl = () => required('LIVEKIT_URL');

const httpUrl = () => publicUrl().replace(/^ws/, 'http');

export const rooms = () =>
  new RoomServiceClient(httpUrl(), required('LIVEKIT_API_KEY'), required('LIVEKIT_API_SECRET'), {
    requestTimeout: 8,
  });

export const webhooks = () =>
  new WebhookReceiver(required('LIVEKIT_API_KEY'), required('LIVEKIT_API_SECRET'));

export async function joinToken(room: string, identity: string, name: string, isHost: boolean, metadata = '') {
  const at = new AccessToken(required('LIVEKIT_API_KEY'), required('LIVEKIT_API_SECRET'), {
    identity,
    name,
    metadata,
    ttl: isHost ? '12h' : '2h',
  });
  at.addGrant({
    room,
    roomJoin: true,
    canPublish: isHost,
    canPublishSources: isHost ? [TrackSource.CAMERA, TrackSource.MICROPHONE] : undefined,
    canSubscribe: true,
    canPublishData: false, // comments and likes go through the API
    canUpdateOwnMetadata: false,
  });
  return at.toJwt();
}

/** Server-to-room event. Delivery is best effort: the database is the record. */
export async function broadcast(room: string, event: Record<string, unknown>) {
  try {
    await rooms().sendData(room, new TextEncoder().encode(JSON.stringify(event)), DataPacket_Kind.RELIABLE, {
      topic: 'events',
    });
  } catch (e) {
    console.warn('broadcast failed', (e as Error).message);
  }
}
