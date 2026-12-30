import type { ReactNode } from 'react';

export const metadata = { title: 'LiveStream' };

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body style={{ margin: 0, background: '#08070d', color: '#fff', fontFamily: 'system-ui, sans-serif' }}>
        <main style={{ maxWidth: 640, margin: '0 auto', padding: 24, lineHeight: 1.6 }}>{children}</main>
      </body>
    </html>
  );
}
