import { route } from '@/lib/http';
import { rooms } from '@/lib/livekit';
import { getStream, hostIdentity } from '@/lib/streams';

/** Signed-in viewers by name; guests only as a number. */
export const GET = route(async (_req, { id }) => {
  const stream = await getStream(id);
  if (stream.status !== 'live') return { count: 0, guests: 0, viewers: [] };
  const all = (await rooms().listParticipants(id).catch(() => []))
    .filter((p) => p.identity !== hostIdentity(stream.host_id));
  const seen = new Map<string, { id: string; displayName: string; avatarUrl: string | null }>();
  for (const p of all) {
    if (!p.identity.startsWith('u:') || !p.metadata) continue;
    const meta = JSON.parse(p.metadata) as { userId: string; avatarUrl: string | null };
    seen.set(meta.userId, { id: meta.userId, displayName: p.name, avatarUrl: meta.avatarUrl });
  }
  return { count: all.length, guests: all.filter((p) => p.identity.startsWith('guest:')).length, viewers: [...seen.values()] };
});
