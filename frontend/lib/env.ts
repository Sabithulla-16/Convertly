const DEFAULT_API_URL = 'http://localhost:8000';
const DEFAULT_SITE_URL = 'http://localhost:3000';
const DEFAULT_API_TIMEOUT_MS = 15_000;

function stripTrailingSlash(url: string): string {
  return url.replace(/\/+$/, '');
}

export const env = {
  apiUrl: stripTrailingSlash(process.env.NEXT_PUBLIC_API_URL || DEFAULT_API_URL),
  siteUrl: stripTrailingSlash(process.env.NEXT_PUBLIC_SITE_URL || DEFAULT_SITE_URL),
  apiTimeoutMs: (() => {
    const parsed = Number(process.env.NEXT_PUBLIC_API_TIMEOUT_MS);
    return Number.isFinite(parsed) && parsed > 0 ? parsed : DEFAULT_API_TIMEOUT_MS;
  })(),
} as const;
