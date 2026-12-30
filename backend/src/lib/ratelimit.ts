import type { NextRequest } from 'next/server';
import { one } from './db';
import { HttpError } from './http';

/** Fixed-window limiter in Postgres, shared by all serverless instances. */
export async function rateLimit(key: string, limit: number, windowSec: number) {
  if (process.env.DISABLE_RATE_LIMIT === '1' && process.env.NODE_ENV !== 'production') return;
  const row = await one<{ count: number }>(
    `INSERT INTO rate_limits (key, window_start, count) VALUES ($1, now(), 1)
     ON CONFLICT (key) DO UPDATE SET
       count = CASE WHEN rate_limits.window_start < now() - make_interval(secs => $2) THEN 1
                    ELSE rate_limits.count + 1 END,
       window_start = CASE WHEN rate_limits.window_start < now() - make_interval(secs => $2) THEN now()
                           ELSE rate_limits.window_start END
     RETURNING count`,
    [key, windowSec],
  );
  if (row!.count > limit) throw new HttpError(429, 'rate_limited', 'Too many requests. Please wait a moment.');
}

export const clientIp = (req: NextRequest) =>
  req.headers.get('x-real-ip') ?? req.headers.get('x-forwarded-for')?.split(',')[0].trim() ?? 'unknown';
