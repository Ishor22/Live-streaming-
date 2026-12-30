/** Server-only configuration. Nothing here is ever sent to the app. */
export function required(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`Missing environment variable ${name}`);
  return v;
}
export const optional = (name: string): string | undefined => process.env[name] || undefined;
