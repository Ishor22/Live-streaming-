import { notFound } from 'next/navigation';
import { one } from '@/lib/db';

export const dynamic = 'force-dynamic';

/** Landing page for shared links: offers to open the stream in the app. */
export default async function Share({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!/^[0-9a-f-]{36}$/i.test(id)) notFound();
  const s = await one<{ title: string; status: string; display_name: string }>(
    `SELECT s.title, s.status, u.display_name FROM streams s JOIN users u ON u.id = s.host_id
     WHERE s.id = $1 AND u.status = 'active'`,
    [id],
  );
  if (!s) notFound();
  return (
    <>
      <h1>{s.title}</h1>
      <p>{s.display_name} {s.status === 'live' ? 'is live now.' : 'has finished this broadcast.'}</p>
      {s.status === 'live' && (
        <p>
          <a
            href={`livestream://live/${id}`}
            style={{ display: 'inline-block', background: '#7c3aed', color: '#fff', padding: '12px 24px', borderRadius: 24, textDecoration: 'none' }}
          >
            Watch in the app
          </a>
        </p>
      )}
    </>
  );
}
