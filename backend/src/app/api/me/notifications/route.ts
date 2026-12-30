import { requireUser } from '@/lib/auth';
import { query } from '@/lib/db';
import { route } from '@/lib/http';
import { mediaUrl } from '@/lib/media';

export const GET = route(async (req) => {
  const me = await requireUser(req);
  const rows = await query(
    `SELECT n.id, n.type, n.created_at, n.read_at, u.id AS actor_id, u.display_name, u.avatar_id,
            s.id AS stream_id, s.status, s.title
     FROM notifications n JOIN users u ON u.id = n.actor_id LEFT JOIN streams s ON s.id = n.stream_id
     WHERE n.user_id = $1 AND u.status = 'active' ORDER BY n.id DESC LIMIT 50`, [me.id]);
  return {
    unread: rows.filter((r) => !r.read_at).length,
    notifications: rows.map((r) => ({
      id: r.id, type: r.type, createdAt: r.created_at, read: Boolean(r.read_at),
      actor: { id: r.actor_id, displayName: r.display_name, avatarUrl: mediaUrl(r.avatar_id) },
      streamId: r.stream_id, streamLive: r.status === 'live', title: r.title,
    })),
  };
});

/** Marks everything as read. */
export const POST = route(async (req) => {
  const me = await requireUser(req);
  await query('UPDATE notifications SET read_at = now() WHERE user_id = $1 AND read_at IS NULL', [me.id]);
});
