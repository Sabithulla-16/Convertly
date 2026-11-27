'use client';

import { useCallback, useEffect, useRef, useState } from 'react';
import { apiClient } from '@/lib/api/client';
import { useOnlineStatus } from '@/hooks/use-online-status';

export type ServerStatus = 'waking' | 'ready' | 'unreachable';

export interface UseServerStatusOptions {
  /** Maximum total time spent in `waking` before marking `unreachable` (ms). */
  maxWakingMs?: number;
  /** Initial retry delay (ms). */
  baseDelayMs?: number;
  /** Maximum retry delay (ms). */
  maxDelayMs?: number;
  /** Per-request timeout for `/health` pings (ms). */
  pingTimeoutMs?: number;
  /** Delay before showing the `waking` banner on a slow initial ping (ms). */
  wakingThresholdMs?: number;
}

export interface UseServerStatusResult {
  status: ServerStatus;
  isOnline: boolean;
  elapsedSeconds: number;
  retry: () => void;
}

/**
 * Computes exponential backoff with +/-20% jitter.
 */
export function computeBackoffWithJitter(
  attempt: number,
  baseDelayMs = 1500,
  maxDelayMs = 10_000,
): number {
  const exponential = Math.min(maxDelayMs, baseDelayMs * 2 ** Math.max(0, attempt));
  const jitterFactor = 0.8 + Math.random() * 0.4;
  return Math.round(exponential * jitterFactor);
}

/**
 * Pings `GET /health` on load to detect cold starts and server availability.
 * Automatically retries with exponential backoff and jitter while waking,
 * pauses when offline, and resumes automatically when connectivity returns.
 */
export function useServerStatus(options: UseServerStatusOptions = {}): UseServerStatusResult {
  const {
    maxWakingMs = 75_000,
    baseDelayMs = 1500,
    maxDelayMs = 10_000,
    pingTimeoutMs = 8000,
    wakingThresholdMs = 1200,
  } = options;

  const isOnline = useOnlineStatus();
  const [status, setStatus] = useState<ServerStatus>('ready');
  const [elapsedSeconds, setElapsedSeconds] = useState(0);
  const [runId, setRunId] = useState(0);

  const wakingStartedAtRef = useRef<number | null>(null);

  const retry = useCallback(() => {
    wakingStartedAtRef.current = null;
    setElapsedSeconds(0);
    setStatus('waking');
    setRunId((prev) => prev + 1);
  }, []);

  useEffect(() => {
    if (!isOnline) {
      return;
    }

    let cancelled = false;
    let attempt = 0;
    let retryTimer: ReturnType<typeof setTimeout> | null = null;
    let thresholdTimer: ReturnType<typeof setTimeout> | null = null;
    let elapsedTimer: ReturnType<typeof setInterval> | null = null;
    let activeController: AbortController | null = null;

    const clearTimers = () => {
      if (retryTimer) clearTimeout(retryTimer);
      if (thresholdTimer) clearTimeout(thresholdTimer);
      if (elapsedTimer) clearInterval(elapsedTimer);
      retryTimer = null;
      thresholdTimer = null;
      elapsedTimer = null;
    };

    const startWakingClock = () => {
      if (wakingStartedAtRef.current === null) {
        wakingStartedAtRef.current = Date.now();
        setElapsedSeconds(0);
      }
      if (!elapsedTimer) {
        elapsedTimer = setInterval(() => {
          if (wakingStartedAtRef.current !== null) {
            const secs = Math.floor((Date.now() - wakingStartedAtRef.current) / 1000);
            setElapsedSeconds(secs);
          }
        }, 1000);
      }
    };

    const ping = async () => {
      if (cancelled) return;

      activeController = new AbortController();

      if (attempt === 0 && wakingStartedAtRef.current === null) {
        thresholdTimer = setTimeout(() => {
          if (!cancelled) {
            startWakingClock();
            setStatus('waking');
          }
        }, wakingThresholdMs);
      }

      try {
        await apiClient.getHealth({
          signal: activeController.signal,
          timeoutMs: pingTimeoutMs,
        });

        if (cancelled) return;
        clearTimers();
        wakingStartedAtRef.current = null;
        setElapsedSeconds(0);
        setStatus('ready');
      } catch {
        if (cancelled) return;
        if (thresholdTimer) {
          clearTimeout(thresholdTimer);
          thresholdTimer = null;
        }

        startWakingClock();
        const elapsedMs =
          wakingStartedAtRef.current !== null ? Date.now() - wakingStartedAtRef.current : 0;

        if (elapsedMs >= maxWakingMs) {
          if (elapsedTimer) {
            clearInterval(elapsedTimer);
            elapsedTimer = null;
          }
          setStatus('unreachable');
          return;
        }

        setStatus('waking');
        const delay = computeBackoffWithJitter(attempt, baseDelayMs, maxDelayMs);
        attempt += 1;
        retryTimer = setTimeout(() => {
          void ping();
        }, delay);
      }
    };

    void ping();

    return () => {
      cancelled = true;
      activeController?.abort();
      clearTimers();
    };
  }, [isOnline, runId, maxWakingMs, baseDelayMs, maxDelayMs, pingTimeoutMs, wakingThresholdMs]);

  return {
    status,
    isOnline,
    elapsedSeconds,
    retry,
  };
}
