import { one } from '@/lib/db';
import { emailConfigured } from '@/lib/email';
import { route } from '@/lib/http';

export const dynamic = 'force-dynamic';

export const GET = route(async () => {
  await one('SELECT 1');
  return { ok: true, passwordReset: emailConfigured(), push: Boolean(process.env.FIREBASE_SERVICE_ACCOUNT) };
});
