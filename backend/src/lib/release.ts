const REPO = 'Ishor22/Live-streaming-';
const ASSET = 'LiveStream.apk';

/** Stable link to the APK of the newest GitHub release. */
export const APK_URL = `https://github.com/${REPO}/releases/latest/download/${ASSET}`;
export const RELEASES_URL = `https://github.com/${REPO}/releases`;

export interface Release {
  version: string;
  date: string;
  size: number;
  sha256: string | null;
}

/** Details of the newest published release, or null if GitHub cannot be asked right now. */
export async function latestRelease(): Promise<Release | null> {
  try {
    const res = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
      headers: { Accept: 'application/vnd.github+json', 'User-Agent': 'livestream-download-page' },
      next: { revalidate: 300 },
    });
    if (!res.ok) return null;
    const json = (await res.json()) as {
      tag_name: string;
      published_at: string;
      assets: { name: string; size: number; digest?: string | null }[];
    };
    const apk = json.assets.find((a) => a.name === ASSET);
    if (!apk) return null;
    return {
      version: json.tag_name.replace(/^v/, ''),
      date: json.published_at,
      size: apk.size,
      sha256: apk.digest?.replace(/^sha256:/, '') ?? null,
    };
  } catch {
    return null;
  }
}
