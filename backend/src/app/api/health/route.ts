import { one } from '@/lib/db';
import { emailConfigured } from '@/lib/email';
import { route } from '@/lib/http';

export const dynamic = 'force-dynamic';

export const GET = route(async () => {
  await one('SELECT 1');
  return { ok: true, streaming: Boolean(process.env.LIVEKIT_URL && process.env.LIVEKIT_API_KEY && process.env.LIVEKIT_API_SECRET),
    passwordReset: emailConfigured(), push: Boolean(process.env.FIREBASE_SERVICE_ACCOUNT) };
});
