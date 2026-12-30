// Starts a throwaway Postgres database, a local LiveKit server and the built API.
// Needs: a running Postgres (TEST_PG_URL) and a LiveKit server binary (LIVEKIT_BIN).
import { execFileSync, spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import pg from 'pg';

const PG = process.env.TEST_PG_URL ?? 'postgres://postgres:postgres@127.0.0.1:5432/postgres';
const BIN = process.env.LIVEKIT_BIN ?? 'livekit-server';
const API_PORT = 3100;
const MAIL_PORT = 3101;
const key = 'testkey';
const secret = 'test-secret-that-is-at-least-32-characters-long';

const waitFor = async (url) => {
  for (let i = 0; i < 120; i++) {
    try {
      await fetch(url);
      return;
    } catch {
      await new Promise((r) => setTimeout(r, 500));
    }
  }
  throw new Error(`timed out waiting for ${url}`);
};

export default async function setup() {
  const admin = new pg.Client({ connectionString: PG });
  await admin.connect();
  await admin.query('DROP DATABASE IF EXISTS livestream_test WITH (FORCE)');
  await admin.query('CREATE DATABASE livestream_test');
  await admin.end();
  const db = new URL(PG);
  db.pathname = '/livestream_test';
  const env = {
    ...process.env,
    DATABASE_URL: db.toString(),
    DATABASE_URL_UNPOOLED: db.toString(),
    JWT_SECRET: secret,
    LIVEKIT_URL: 'ws://127.0.0.1:7880',
    LIVEKIT_API_KEY: key,
    LIVEKIT_API_SECRET: secret,
    RECONCILE_INTERVAL_MS: '0',
    HOST_GRACE_SECONDS: '3',
    RESEND_API_KEY: 'test',
    RESEND_API_URL: `http://127.0.0.1:${MAIL_PORT}`,
    EMAIL_FROM: 'test@example.com',
    FIREBASE_SERVICE_ACCOUNT: '',
  };
  execFileSync('node', ['scripts/migrate.mjs'], { env, stdio: 'inherit' });
  execFileSync('node', ['scripts/migrate.mjs'], { env, stdio: 'inherit' }); // must be re-runnable

  // Stand-in for the email provider so reset codes can be read by the tests.
  const mails = [];
  const mail = createServer((req, res) => {
    let data = '';
    req.on('data', (c) => (data += c));
    req.on('end', () => {
      if (req.method === 'POST') mails.push(JSON.parse(data));
      res.setHeader('content-type', 'application/json');
      res.end(req.method === 'POST' ? '{}' : JSON.stringify(mails));
    });
  }).listen(MAIL_PORT);

  const dir = mkdtempSync(join(tmpdir(), 'lk-'));
  writeFileSync(
    join(dir, 'livekit.yaml'),
    `port: 7880\nbind_addresses: ['127.0.0.1']\nrtc:\n  tcp_port: 7881\n  udp_port: 7882\n  use_external_ip: false\n  node_ip: 127.0.0.1\n  enable_loopback_candidate: true\nkeys:\n  ${key}: ${secret}\nwebhook:\n  api_key: ${key}\n  urls: ['http://127.0.0.1:${API_PORT}/api/livekit/webhook']\n`,
  );
  const lk = spawn(BIN, ['--config', join(dir, 'livekit.yaml')], { stdio: 'ignore' });
  const api = spawn('node_modules/.bin/next', ['start', '-p', String(API_PORT)], {
    env: { ...env, NODE_ENV: 'production' },
    stdio: ['ignore', 'ignore', 'inherit'],
  });
  await waitFor('http://127.0.0.1:7880');
  await waitFor(`http://127.0.0.1:${API_PORT}/api/health`);
  process.env.TEST_DATABASE_URL = db.toString();

  return () => {
    api.kill();
    lk.kill();
    mail.close();
  };
}
