import {
  AudioFrame, AudioSource, LocalAudioTrack, LocalVideoTrack, Room, RoomEvent, TrackPublishOptions, TrackSource,
  VideoBufferType, VideoFrame, VideoSource,
} from '@livekit/rtc-node';
import pg from 'pg';

export const API = 'http://127.0.0.1:3100/api';

export interface Res<T = any> { status: number; body: T; }

let ip = 0;
export async function call<T = any>(method: string, path: string, opts: { token?: string; body?: unknown; ip?: string } = {}): Promise<Res<T>> {
  const res = await fetch(API + path, {
    method,
    headers: {
      'content-type': 'application/json',
      // A fresh client address per call keeps per-IP limits from interfering between tests.
      'x-real-ip': opts.ip ?? `10.${(ip >> 16) & 255}.${(ip >> 8) & 255}.${ip++ & 255}`,
      ...(opts.token ? { authorization: `Bearer ${opts.token}` } : {}),
    },
    body: opts.body === undefined ? undefined : JSON.stringify(opts.body),
  });
  const text = await res.text();
  return { status: res.status, body: (text.startsWith('{') ? JSON.parse(text) : text) as T };
}

let n = 0;
export async function newUser(name = 'user') {
  const tag = `${name}${Date.now().toString(36)}${n++}`.slice(0, 24);
  const email = `${tag}@example.com`;
  const res = await call('POST', '/auth/register', {
    body: { email, password: 'password123', username: tag, displayName: name },
  });
  if (res.status !== 200) throw new Error(JSON.stringify(res.body));
  return { email, id: res.body.user.id as string, token: res.body.accessToken as string, refresh: res.body.refreshToken as string, username: tag };
}

export async function sql(query: string, params: unknown[] = []) {
  const c = new pg.Client({
    connectionString: process.env.TEST_DATABASE_URL ?? 'postgres://postgres:postgres@127.0.0.1:5432/livestream_test',
  });
  await c.connect();
  try {
    return (await c.query(query, params)).rows;
  } finally {
    await c.end();
  }
}

export async function connect(url: string, token: string) {
  const room = new Room();
  const events: any[] = [];
  room.on(RoomEvent.DataReceived, (payload: Uint8Array) => events.push(JSON.parse(new TextDecoder().decode(payload))));
  const tracks: string[] = [];
  const frames = { video: 0 };
  room.on(RoomEvent.TrackSubscribed, (track) => tracks.push(String(track.kind)));
  await room.connect(url, token, { autoSubscribe: true, dynacast: false });
  return { room, events, tracks, frames };
}

/** Publishes a synthetic camera and microphone until stopped. */
export async function publish(room: Room) {
  const video = new VideoSource(320, 240);
  const audio = new AudioSource(48000, 1);
  const vTrack = LocalVideoTrack.createVideoTrack('camera', video);
  const aTrack = LocalAudioTrack.createAudioTrack('microphone', audio);
  const vOpts = new TrackPublishOptions();
  vOpts.source = TrackSource.SOURCE_CAMERA;
  const aOpts = new TrackPublishOptions();
  aOpts.source = TrackSource.SOURCE_MICROPHONE;
  await room.localParticipant!.publishTrack(vTrack, vOpts);
  await room.localParticipant!.publishTrack(aTrack, aOpts);
  const pixels = new Uint8Array(320 * 240 * 4).fill(128);
  const timer = setInterval(() => {
    video.captureFrame(new VideoFrame(pixels, 320, 240, VideoBufferType.RGBA));
    void audio.captureFrame(new AudioFrame(new Int16Array(480), 48000, 1, 480)).catch(() => {});
  }, 50);
  return () => clearInterval(timer);
}

export async function until(check: () => boolean | Promise<boolean>, ms = 15000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (await check()) return;
    await new Promise((r) => setTimeout(r, 150));
  }
  throw new Error('condition not met in time');
}
