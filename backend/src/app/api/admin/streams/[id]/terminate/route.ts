import { audit } from '@/lib/admin';
import { requireAdmin } from '@/lib/auth';
import { route } from '@/lib/http';
import { endStream, getStream } from '@/lib/streams';

export const POST = route(async (req, { id }) => {
  const admin = await requireAdmin(req);
  await getStream(id);
  const ended = await endStream(id, 'admin');
  if (ended) await audit(admin.id, 'terminate_stream', id);
  return { ended };
});
