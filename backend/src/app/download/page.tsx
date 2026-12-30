import { APK_URL, latestRelease, RELEASES_URL } from '@/lib/release';

export const metadata = {
  title: 'Download LiveStream for Android',
  description: 'Watch and broadcast live video on your Android phone.',
};
export const revalidate = 300;

const link = { color: '#a970ff' };
const card = { background: '#14121f', border: '1px solid #2c2840', borderRadius: 16, padding: 20, margin: '20px 0' };

export default async function Download() {
  const release = await latestRelease();
  return (
    <>
      <header style={{ textAlign: 'center' }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src="/icon.png" alt="LiveStream logo" width={112} height={112} style={{ borderRadius: 26 }} />
        <h1 style={{ margin: '12px 0 4px' }}>LiveStream</h1>
        <p style={{ color: '#9d99ae', margin: 0 }}>
          Watch live video without an account. Sign in to go live, comment, like and follow creators.
        </p>
        <a
          href={APK_URL}
          style={{
            display: 'inline-block', margin: '24px 0 8px', padding: '16px 40px', borderRadius: 999,
            background: 'linear-gradient(90deg,#8a2bf2,#6a35f5)', color: '#fff', fontWeight: 700,
            textDecoration: 'none',
          }}
        >
          Download APK
        </a>
        <p style={{ color: '#9d99ae', margin: 0, fontSize: 14 }}>For Android 7.0 and newer</p>
      </header>

      <section style={card}>
        {release ? (
          <dl style={{ display: 'grid', gridTemplateColumns: 'auto 1fr', gap: '6px 16px', margin: 0 }}>
            <dt>Version</dt>
            <dd style={{ margin: 0 }}>{release.version}</dd>
            <dt>File size</dt>
            <dd style={{ margin: 0 }}>{(release.size / 1024 / 1024).toFixed(1)} MB</dd>
            <dt>Release date</dt>
            <dd style={{ margin: 0 }}>
              {new Date(release.date).toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' })}
            </dd>
            {release.sha256 && (
              <>
                <dt>SHA-256</dt>
                <dd style={{ margin: 0, fontSize: 12, wordBreak: 'break-all' }}>{release.sha256}</dd>
              </>
            )}
          </dl>
        ) : (
          <p style={{ margin: 0 }}>
            Version details are on the <a style={link} href={RELEASES_URL}>releases page</a>.
          </p>
        )}
      </section>

      <section style={card}>
        <h2 style={{ marginTop: 0 }}>How to install</h2>
        <ol>
          <li>Tap <strong>Download APK</strong> on your Android phone.</li>
          <li>Open the downloaded file.</li>
          <li>If Android asks, allow your browser to install unknown apps, then go back and tap <strong>Install</strong>.</li>
          <li>Open LiveStream. Allow camera and microphone only when you want to broadcast.</li>
        </ol>
      </section>

      <p style={{ textAlign: 'center' }}>
        <a style={link} href="/privacy">Privacy Policy</a> · <a style={link} href="/terms">Terms of Service</a>
      </p>
    </>
  );
}
