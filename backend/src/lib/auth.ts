import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { jwtVerify, SignJWT } from 'jose';
import type { NextRequest } from 'next/server';
import { one, query } from './db';
import { required } from './env';
import { HttpError } from './http';

export interface AuthUser {
  id: string;
  username: string;
  display_name: string;
  avatar_id: string | null;
  role: 'user' | 'admin';
}

function secret() {
  const s = required('JWT_SECRET');
  if (s.length < 32) throw new Error('JWT_SECRET must be at least 32 characters');
  return new TextEncoder().encode(s);
}

export const sha256 = (v: string) => createHash('sha256').update(v).digest('hex');

export async function issueTokens(userId: string, familyId: string = randomUUID()) {
  const accessToken = await new SignJWT({})
    .setProtectedHeader({ alg: 'HS256' })
    .setSubject(userId)
    .setIssuedAt()
    .setExpirationTime('15m')
    .sign(secret());
  const refreshToken = randomBytes(32).toString('base64url');
  await query(
    `INSERT INTO refresh_tokens (user_id, family_id, token_hash, expires_at)
     VALUES ($1, $2, $3, now() + interval '60 days')`,
    [userId, familyId, sha256(refreshToken)],
  );
  return { accessToken, refreshToken };
}

/** Returns the signed-in user, or null for guests. A bad or expired token is an error. */
export async function optionalUser(req: NextRequest): Promise<AuthUser | null> {
  const header = req.headers.get('authorization');
  if (!header?.startsWith('Bearer ')) return null;
  let sub: string;
  try {
    const { payload } = await jwtVerify(header.slice(7), secret(), { algorithms: ['HS256'] });
    sub = payload.sub!;
  } catch {
    throw new HttpError(401, 'token_expired', 'Please sign in again');
  }
  const user = await one<AuthUser & { status: string }>(
    'SELECT id, username, display_name, avatar_id, role, status FROM users WHERE id = $1',
    [sub],
  );
  if (!user) throw new HttpError(401, 'account_gone', 'Please sign in again');
  if (user.status !== 'active') throw new HttpError(403, 'suspended', 'This account is suspended');
  return user;
}

export async function requireUser(req: NextRequest): Promise<AuthUser> {
  const user = await optionalUser(req);
  if (!user) throw new HttpError(401, 'login_required', 'Please sign in to continue');
  return user;
}

export async function requireAdmin(req: NextRequest): Promise<AuthUser> {
  const user = await requireUser(req);
  if (user.role !== 'admin') throw new HttpError(403, 'forbidden', 'Admins only');
  return user;
}
