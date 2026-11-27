'use client';

import { AlertCircle, Clock, RefreshCw, WifiOff } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { useServerStatus } from '@/hooks/use-server-status';

export function ConnectivityBanner() {
  const { status, isOnline, elapsedSeconds, retry } = useServerStatus();

  if (!isOnline) {
    return (
      <div
        role="status"
        aria-live="polite"
        className="border-b border-border bg-status-warning-tint text-text"
      >
        <div className="mx-auto flex max-w-6xl items-center gap-3 px-4 py-3 text-sm sm:px-6">
          <WifiOff
            className="h-4 w-4 shrink-0 text-status-warning"
            strokeWidth={1.75}
            aria-hidden="true"
          />
          <p className="font-medium">
            You are offline. Connection checks will resume automatically when you are back online.
          </p>
        </div>
      </div>
    );
  }

  if (status === 'waking') {
    return (
      <div
        role="status"
        aria-live="polite"
        className="border-b border-border bg-status-info-tint text-text"
      >
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 px-4 py-3 text-sm sm:px-6">
          <div className="flex items-center gap-3">
            <Clock
              className="h-4 w-4 shrink-0 text-primary-text"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <p className="font-medium">Waking up the server, this can take up to a minute</p>
          </div>
          <span className="font-mono text-xs tabular-nums text-text-muted">
            Elapsed: {elapsedSeconds}s
          </span>
        </div>
      </div>
    );
  }

  if (status === 'unreachable') {
    return (
      <div
        role="alert"
        aria-live="assertive"
        className="border-b border-border bg-status-error-tint text-text"
      >
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-3 px-4 py-3 text-sm sm:px-6">
          <div className="flex items-center gap-3">
            <AlertCircle
              className="h-4 w-4 shrink-0 text-status-error"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <p className="font-medium">
              The conversion server is temporarily unreachable. Please try again.
            </p>
          </div>
          <Button variant="outline" size="sm" onClick={retry}>
            <RefreshCw className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
            Retry
          </Button>
        </div>
      </div>
    );
  }

  return null;
}
