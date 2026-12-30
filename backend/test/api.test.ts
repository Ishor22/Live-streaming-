import { describe, expect, it } from 'vitest';
import { API, call, newUser, sql } from './helpers';

const png = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==', 'base64',
).toString('base64');

describe('authentication', () => {
  it('registers, rejects duplicates and weak input, and never stores the password', async () => {
    const a = await newUser('alice');
    const dup = await call('POST', '/auth/register', {
      body: { email: a.email.toUpperCase(), password: 'password123', username: 'other_name', displayName: 'x' },
    });
    expect(dup.body.error.code).toBe('email_taken');
    const dupName = await call('POST', '/auth/register', {
      body: { email: 'z@example.com', password: 'password123', username: a.username.toUpperCase(), displayName: 'x' },
    });
    expect(dupName.body.error.code).toBe('username_taken');
    const weak = await call('POST', '/auth/register', {
      body: { email: 'y@example.com', password: 'short', username: 'yyy', displayName: 'y' },
    });
    expect(weak.status).toBe(400);
    const [row] = await sql('SELECT password_hash FROM users WHERE id = $1', [a.id]);
    expect(row.password_hash).toMatch(/^scrypt\$/);
    expect(row.password_hash).not.toContain('password123');
  });

  it('logs in and rejects a wrong password', async () => {
    const a = await newUser();
    expect((await call('POST', '/auth/login', { body: { email: a.email, password: 'password123' } })).status).toBe(200);
    expect((await call('POST', '/auth/login', { body: { email: a.email, password: 'nope-nope' } })).status).toBe(401);
    expect((await call('POST', '/auth/login', { body: { email: 'no@example.com', password: 'nope-nope' } })).status).toBe(401);
  });

  it('rate limits repeated login attempts for one account', async () => {
    const a = await newUser();
    let last = 0;
    for (let i = 0; i < 11; i++) last = (await call('POST', '/auth/login', { body: { email: a.email, password: 'wrong-pass' } })).status;
    expect(last).toBe(429);
  });

  it('rotates refresh tokens, revokes the family on reuse, and logs out', async () => {
    const a = await newUser();
    const next = await call('POST', '/auth/refresh', { body: { refreshToken: a.refresh } });
    expect(next.status).toBe(200);
    await sql("UPDATE refresh_tokens SET used_at = now() - interval '1 minute' WHERE used_at IS NOT NULL AND user_id = $1", [a.id]);
    expect((await call('POST', '/auth/refresh', { body: { refreshToken: a.refresh } })).status).toBe(401);
    expect((await call('POST', '/auth/refresh', { body: { refreshToken: next.body.refreshToken } })).status).toBe(401);
    const b = await newUser();
    await call('POST', '/auth/logout', { body: { refreshToken: b.refresh } });
    expect((await call('POST', '/auth/refresh', { body: { refreshToken: b.refresh } })).status).toBe(401);
  });

  it('resets a forgotten password with an emailed code', async () => {
    const a = await newUser();
    expect((await call('POST', '/auth/forgot-password', { body: { email: a.email } })).status).toBe(200);
    expect((await call('POST', '/auth/forgot-password', { body: { email: 'ghost@example.com' } })).status).toBe(200);
    let code = '';
    for (let i = 0; i < 50 && !code; i++) {
      const mails = await (await fetch('http://127.0.0.1:3101')).json();
      code = mails.find((m: any) => m.to[0] === a.email)?.text.match(/\d{6}/)?.[0] ?? '';
      if (!code) await new Promise((r) => setTimeout(r, 100));
    }
    expect(code).toHaveLength(6);
    const wrong = code === '000000' ? '111111' : '000000';
    expect((await call('POST', '/auth/reset-password', { body: { email: a.email, code: wrong, password: 'new-password1' } })).status).toBe(400);
    expect((await call('POST', '/auth/reset-password', { body: { email: a.email, code, password: 'new-password1' } })).status).toBe(200);
    expect((await call('POST', '/auth/login', { body: { email: a.email, password: 'new-password1' } })).status).toBe(200);
    expect((await call('POST', '/auth/refresh', { body: { refreshToken: a.refresh } })).status).toBe(401);
  });
});

describe('guest access', () => {
  it('can browse and search but cannot act', async () => {
    const a = await newUser('publiccreator');
    expect((await call('GET', '/streams')).status).toBe(200);
    expect((await call('GET', '/hashtags')).status).toBe(200);
    const found = await call('GET', `/users?q=${a.username}`);
    expect(found.body.users[0].id).toBe(a.id);
    expect(found.body.users[0].email).toBeUndefined();
    for (const [method, path] of [
      ['POST', '/streams'], ['PUT', `/users/${a.id}/follow`], ['PATCH', '/me'], ['GET', '/me'],
      ['POST', '/reports'], ['GET', '/me/following'],
    ]) {
      const res = await call(method, path, { body: method === 'GET' ? undefined : {} });
      expect(res.status, `${method} ${path}`).toBe(401);
      expect(res.body.error.code).toBe('login_required');
    }
  });

  it('returns 404, not 500, for malformed ids', async () => {
    expect((await call('GET', '/users/123')).status).toBe(404);
    expect((await call('GET', '/streams/not-an-id')).status).toBe(404);
  });
});

describe('profiles and following', () => {
  it('edits a profile and uploads a validated avatar', async () => {
    const a = await newUser();
    const edited = await call('PATCH', '/me', { token: a.token, body: { displayName: 'New Name' } });
    expect(edited.body.displayName).toBe('New Name');
    const bad = await call('PUT', '/me/avatar', { token: a.token, body: { image: Buffer.from('<svg/>').toString('base64') } });
    expect(bad.body.error.code).toBe('invalid_image');
    const ok = await call('PUT', '/me/avatar', { token: a.token, body: { image: png } });
    const image = await fetch(API.replace('/api', '') + ok.body.avatarUrl);
    expect(image.headers.get('content-type')).toBe('image/png');
  });

  it('follows, unfollows, notifies and blocks', async () => {
    const a = await newUser();
    const b = await newUser();
    const f = await call('PUT', `/users/${b.id}/follow`, { token: a.token });
    expect(f.body).toMatchObject({ followers: 1, isFollowing: true });
    expect((await call('PUT', `/users/${a.id}/follow`, { token: a.token })).status).toBe(400);
    expect((await call('GET', '/me/following', { token: a.token })).body.users.map((u: any) => u.id)).toEqual([b.id]);
    expect((await call('GET', `/users/${b.id}/followers`)).body.users[0].id).toBe(a.id);
    expect((await call('GET', '/me/notifications', { token: b.token })).body.unread).toBe(1);
    await call('PUT', `/users/${a.id}/block`, { token: b.token });
    expect((await call('GET', '/me/following', { token: a.token })).body.users).toEqual([]);
    expect((await call('PUT', `/users/${b.id}/follow`, { token: a.token })).status).toBe(403);
    await call('DELETE', `/users/${a.id}/block`, { token: b.token });
    await call('PUT', `/users/${b.id}/follow`, { token: a.token });
    expect((await call('DELETE', `/users/${b.id}/follow`, { token: a.token })).body.followers).toBe(0);
  });

  it('deletes an account only with the right password', async () => {
    const a = await newUser();
    expect((await call('DELETE', '/me', { token: a.token, body: { password: 'wrong-pass' } })).status).toBe(400);
    expect((await call('DELETE', '/me', { token: a.token, body: { password: 'password123' } })).status).toBe(200);
    expect((await call('GET', '/me', { token: a.token })).status).toBe(401);
    expect((await call('GET', `/users/${a.id}`)).status).toBe(404);
  });

  it('rejects unsigned webhooks', async () => {
    expect((await call('POST', '/livekit/webhook', { body: { event: 'room_finished' } })).status).toBe(401);
  });
});
