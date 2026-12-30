import { one } from './db';
import { notFound } from './http';
import { mediaUrl } from './media';

/** $1 is always the viewer's id (or null for guests). */
export const USER_SELECT = `
  SELECT u.id, u.username, u.display_name, u.avatar_id,
    (SELECT count(*) FROM follows WHERE followee_id = u.id) AS followers,
    (SELECT count(*) FROM follows WHERE follower_id = u.id) AS following,
    (SELECT COALESCE(sum(like_count), 0)::bigint FROM streams WHERE host_id = u.id) AS likes,
    EXISTS (SELECT 1 FROM follows WHERE follower_id = $1 AND followee_id = u.id) AS is_following,
    EXISTS (SELECT 1 FROM blocks WHERE blocker_id = $1 AND blocked_id = u.id) AS is_blocked,
    (SELECT id FROM streams WHERE host_id = u.id AND status = 'live') AS live_stream_id,
    (SELECT viewer_count FROM streams WHERE host_id = u.id AND status = 'live') AS live_viewers
  FROM users u`;

export interface UserRow {
  id: string; username: string; display_name: string; avatar_id: string | null;
  followers: number; following: number; likes: number; is_following: boolean; is_blocked: boolean;
  live_stream_id: string | null; live_viewers: number | null;
}

export const userJson = (u: UserRow) => ({
  id: u.id,
  username: u.username,
  displayName: u.display_name,
  avatarUrl: mediaUrl(u.avatar_id),
  followers: u.followers,
  following: u.following,
  likes: u.likes,
  isFollowing: u.is_following,
  isBlocked: u.is_blocked,
  liveStreamId: u.live_stream_id,
  liveViewers: u.live_viewers,
});

export async function getUser(id: string, viewerId: string | null) {
  const row = await one<UserRow>(`${USER_SELECT} WHERE u.id = $2 AND u.status = 'active'`, [viewerId, id]);
  if (!row) throw notFound('User not found');
  return userJson(row);
}

export async function getMe(id: string) {
  const extra = await one<{ email: string; role: string }>('SELECT email, role FROM users WHERE id = $1', [id]);
  return { ...(await getUser(id, id)), ...extra! };
}

/** Escapes LIKE wildcards in user search input. */
export const likePattern = (q: string) => `%${q.replace(/[\\%_]/g, '\\$&')}%`;
