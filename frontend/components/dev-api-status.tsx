'use client';

import { useFormats } from '@/hooks/use-formats';
import { useServerStatus } from '@/hooks/use-server-status';
import { env } from '@/lib/env';

/**
 * Dev-only footer bar displaying API base URL, health state, and `/formats` count.
 * Renders nothing in production builds.
 */
export function DevApiStatus() {
  const { status } = useServerStatus();
  const formatsQuery = useFormats();

  if (process.env.NODE_ENV !== 'development') {
    return null;
  }

  return (
    <div
      aria-label="Developer API status"
      className="border-t border-border bg-bg px-4 py-2 font-mono text-xs text-text-muted sm:px-6"
    >
      <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2">
        <span>API: {env.apiUrl}</span>
        <div className="flex flex-wrap items-center gap-4">
          <span>Health: {status}</span>
          <span>
            Formats:{' '}
            {formatsQuery.isLoading
              ? 'loading'
              : formatsQuery.isError
                ? 'error (check schema/CORS)'
                : `${formatsQuery.data?.length ?? 0} pairs`}
          </span>
        </div>
      </div>
    </div>
  );
}
