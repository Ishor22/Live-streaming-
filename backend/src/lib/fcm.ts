import { importPKCS8, SignJWT } from 'jose';
import { query } from './db';
import { optional } from './env';

interface ServiceAccount { project_id: string; client_email: string; private_key: string; }

function serviceAccount(): ServiceAccount | null {
  const raw = optional('FIREBASE_SERVICE_ACCOUNT');
  return raw ? (JSON.parse(raw) as ServiceAccount) : null;
}

let cached: { token: string; expires: number } | null = null;

async function accessToken(sa: ServiceAccount) {
  if (cached && cached.expires > Date.now() + 60_000) return cached.token;
  const assertion = await new SignJWT({ scope: 'https://www.googleapis.com/auth/firebase.messaging' })
    .setProtectedHeader({ alg: 'RS256' })
    .setIssuer(sa.client_email)
    .setAudience('https://oauth2.googleapis.com/token')
    .setIssuedAt()
    .setExpirationTime('1h')
    .sign(await importPKCS8(sa.private_key, 'RS256'));
  const res = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }),
  });
  if (!res.ok) throw new Error(`FCM auth failed: ${res.status}`);
  const json = (await res.json()) as { access_token: string; expires_in: number };
  cached = { token: json.access_token, expires: Date.now() + json.expires_in * 1000 };
  return json.access_token;
}

/** Sends to every device of the given users. A no-op when Firebase is not configured. */
export async function pushToUsers(userIds: string[], title: string, bodyText: string, data: Record<string, string>) {
  const sa = serviceAccount();
  if (!sa || userIds.length === 0) return;
  const devices = await query<{ token: string }>('SELECT token FROM device_tokens WHERE user_id = ANY($1)', [userIds]);
  if (devices.length === 0) return;
  const bearer = await accessToken(sa);
  for (let i = 0; i < devices.length; i += 100) {
    await Promise.all(
      devices.slice(i, i + 100).map(async ({ token }) => {
        const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${bearer}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ message: { token, notification: { title, body: bodyText }, data } }),
        });
        // UNREGISTERED tokens are dead; remove them.
        if (res.status === 404) await query('DELETE FROM device_tokens WHERE token = $1', [token]);
      }),
    );
  }
}
