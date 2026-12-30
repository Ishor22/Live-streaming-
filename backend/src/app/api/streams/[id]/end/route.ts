import { requireUser } from '@/lib/auth';
import { notFound, route } from '@/lib/http';
import { endStream, getStream, streamJson } from '@/lib/streams';

export const POST = route(async (req, { id }) => {
  const me = await requireUser(req);
  if ((await getStream(id)).host_id !== me.id) throw notFound();
  await endStream(id, 'host');
  return { stream: streamJson(await getStream(id)) };
});
