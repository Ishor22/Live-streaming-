import { dispose } from '@livekit/rtc-node';
import { afterAll, describe, expect, it } from 'vitest';
import { call, connect, newUser, publish, sql, until } from './helpers';

const cleanups: (() => unknown)[] = [];
afterAll(async () => {
  for (const c of cleanups) await c();
  await dispose();
});

async function goLive(title = 'Music night #music') {
  const host = await newUser('host');
  const created = await call('POST', '/streams', { token: host.token, body: { title } });
  expect(created.status).toBe(200);
  const peer = await connect(created.body.url, created.body.token);
  const stop = await publish(peer.room);
  cleanups.push(stop, () => peer.room.disconnect());
  const id = created.body.stream.id as string;
  const started = await call('POST', `/streams/${id}/start`, { token: host.token });
  expect(started.body.stream?.status, JSON.stringify(started.body)).toBe('live');
  return { host, id, peer, stop };
}

async function watch(id: string, token?: string) {
  const t = await call('POST', `/streams/${id}/token`, { token });
  expect(t.status).toBe(200);
  const viewer = await connect(t.body.url, t.body.token);
  cleanups.push(() => viewer.room.disconnect());
  return viewer;
}

describe('live streaming against a real LiveKit server', () => {
  it('is not listed until the host actually publishes', async () => {
    const host = await newUser();
    const created = await call('POST', '/streams', { token: host.token, body: { title: 'Not yet' } });
    const id = created.body.stream.id;
    expect((await call('POST', `/streams/${id}/start`, { token: host.token })).body.error.code).toBe('not_publishing');
    expect((await call('GET', '/streams')).body.streams.find((s: any) => s.id === id)).toBeUndefined();
    expect((await call('POST', `/streams/${id}/token`)).status).toBe(410);
    await call('POST', `/streams/${id}/end`, { token: host.token });
  });

  it('delivers media, comments and likes to several viewers, then ends cleanly', async () => {
    const { host, id, peer } = await goLive();
    const fan = await newUser('fan');
    const guest1 = await watch(id);
    const guest2 = await watch(id);
    const member = await watch(id, fan.token);
    await until(() => [guest1, guest2, member].every((v) => v.tracks.length === 2));

    const listed = (await call('GET', '/streams?q=music')).body.streams.find((s: any) => s.id === id);
    expect(listed.host.id).toBe(host.id);
    expect((await call('GET', '/hashtags?q=mus')).body.hashtags[0].tag).toBe('music');
    await until(async () => (await call('GET', `/streams/${id}`)).body.stream.viewerCount === 3);
    const viewers = (await call('GET', `/streams/${id}/viewers`)).body;
    expect(viewers).toMatchObject({ count: 3, guests: 2 });
    expect(viewers.viewers[0].id).toBe(fan.id);

    // Viewers cannot publish media or data themselves.
    await expect(publish(guest1.room)).rejects.toThrow();

    expect((await call('POST', `/streams/${id}/comments`, { body: { body: 'hi' } })).status).toBe(401);
    expect((await call('POST', `/streams/${id}/likes`, { body: {} })).status).toBe(401);
    const posted = await call('POST', `/streams/${id}/comments`, { token: fan.token, body: { body: 'Nice stream!' } });
    expect(posted.status).toBe(200);
    await until(() => [peer, guest1, guest2].every((v) => v.events.some((e) => e.type === 'comment' && e.comment.body === 'Nice stream!')));
    expect((await call('GET', `/streams/${id}/comments`)).body.comments.at(-1).body).toBe('Nice stream!');

    const liked = await call('POST', `/streams/${id}/likes`, { token: fan.token, body: { count: 5 } });
    expect(liked.body.likeCount).toBe(5);
    await until(() => guest1.events.some((e) => e.type === 'likes' && e.likeCount === 5));
    expect((await call('GET', '/me/liked', { token: fan.token })).body.streams[0].id).toBe(id);

    // The host can moderate comments in their own stream.
    const commentId = posted.body.comment.id;
    expect((await call('DELETE', `/comments/${commentId}`, { token: host.token })).status).toBe(200);
    await until(() => guest1.events.some((e) => e.type === 'comment_deleted' && e.id === commentId));
    expect((await call('GET', `/streams/${id}/comments`)).body.comments).toEqual([]);

    expect((await call('POST', `/streams/${id}/end`, { token: fan.token })).status).toBe(404);
    expect((await call('POST', `/streams/${id}/end`, { token: host.token })).body.stream.status).toBe('ended');
    await until(() => guest2.events.some((e) => e.type === 'ended') && !guest2.room.isConnected);
    expect((await call('POST', `/streams/${id}/token`)).status).toBe(410);
    expect((await call('GET', '/me/streams', { token: host.token })).body.streams[0].id).toBe(id);
  });

  it('notifies followers when a creator goes live', async () => {
    const creator = await newUser();
    const follower = await newUser();
    await call('PUT', `/users/${creator.id}/follow`, { token: follower.token });
    const created = await call('POST', '/streams', { token: creator.token, body: { title: 'Hello' } });
    const peer = await connect(created.body.url, created.body.token);
    cleanups.push(await publish(peer.room), () => peer.room.disconnect());
    // The webhook alone must mark the stream live.
    await until(async () => (await sql('SELECT status FROM streams WHERE id = $1', [created.body.stream.id]))[0].status === 'live');
    const n = (await call('GET', '/me/notifications', { token: follower.token })).body.notifications;
    expect(n[0]).toMatchObject({ type: 'live', streamLive: true, streamId: created.body.stream.id });
    expect((await call('GET', '/me/following', { token: follower.token })).body.users[0].liveStreamId).toBe(created.body.stream.id);
  });

  it('keeps a stream through a short host drop and ends it after the grace period', async () => {
    const { id, peer, stop } = await goLive();
    stop();
    await peer.room.disconnect();
    expect((await call('GET', `/streams/${id}`)).body.stream.status).toBe('live');
    await new Promise((r) => setTimeout(r, 4000));
    await until(async () => (await call('GET', `/streams/${id}`)).body.stream.status === 'ended');
    expect((await sql('SELECT end_reason FROM streams WHERE id = $1', [id]))[0].end_reason).toBe('host_left');
  });
});

describe('moderation', () => {
  it('lets only admins terminate streams, resolve reports and suspend accounts', async () => {
    const admin = await newUser('admin');
    await sql("UPDATE users SET role = 'admin' WHERE id = $1", [admin.id]);
    const { host, id } = await goLive('Report me');
    const reporter = await newUser();
    expect((await call('POST', '/reports', { token: reporter.token, body: { streamId: id, reason: 'spam' } })).status).toBe(200);
    expect((await call('GET', '/admin/reports', { token: reporter.token })).status).toBe(403);
    expect((await call('POST', `/admin/streams/${id}/terminate`, { token: reporter.token })).status).toBe(403);

    const report = (await call('GET', '/admin/reports', { token: admin.token })).body.reports.find((r: any) => r.stream_id === id);
    expect(report.target_user_id).toBe(host.id);
    expect((await call('POST', `/admin/streams/${id}/terminate`, { token: admin.token })).body.ended).toBe(true);
    expect((await call('PATCH', `/admin/reports/${report.id}`, { token: admin.token, body: { status: 'resolved' } })).status).toBe(200);

    expect((await call('PUT', `/admin/users/${host.id}/suspend`, { token: admin.token, body: { reason: 'spam' } })).status).toBe(200);
    expect((await call('GET', '/me', { token: host.token })).body.error.code).toBe('suspended');
    expect((await call('POST', '/auth/login', { body: { email: host.email, password: 'password123' } })).status).toBe(403);
    expect((await call('DELETE', `/admin/users/${host.id}/suspend`, { token: admin.token })).status).toBe(200);
    expect((await call('POST', '/auth/login', { body: { email: host.email, password: 'password123' } })).status).toBe(200);
    expect((await call('GET', '/admin/audit', { token: admin.token })).body.entries.length).toBeGreaterThanOrEqual(3);
  });
});
