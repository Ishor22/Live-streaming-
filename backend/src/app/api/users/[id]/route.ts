import { optionalUser } from '@/lib/auth';
import { route } from '@/lib/http';
import { getUser } from '@/lib/users';

export const GET = route(async (req, { id }) => getUser(id, (await optionalUser(req))?.id ?? null));
