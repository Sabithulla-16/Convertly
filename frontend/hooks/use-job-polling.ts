'use client';

import { useEffect, useRef } from 'react';
import { useQuery } from '@tanstack/react-query';
import { apiClient } from '@/lib/api/client';
import type { JobResponse } from '@/lib/validation/api-schemas';

const TERMINAL_STATUSES = new Set(['done', 'failed', 'expired']);

/**
 * Computes adaptive polling interval:
 * 1s for the first 10s, 3s from 10s to 30s, then 5s thereafter.
 */
export function getAdaptivePollInterval(elapsedMs: number): number {
  if (elapsedMs < 10_000) return 1000;
  if (elapsedMs < 30_000) return 3000;
  return 5000;
}

export interface UseJobPollingOptions {
  jobId: string | null;
  enabled: boolean;
  onUpdate?: (job: JobResponse) => void;
  onError?: (error: unknown) => void;
}

/**
 * Polls `GET /jobs/{id}` using TanStack Query with an adaptive interval,
 * automatically stopping on terminal states and pausing when the tab is hidden.
 */
export function useJobPolling({ jobId, enabled, onUpdate, onError }: UseJobPollingOptions) {
  const startedAtRef = useRef<number>(Date.now());

  useEffect(() => {
    if (jobId) {
      startedAtRef.current = Date.now();
    }
  }, [jobId]);

  const query = useQuery<JobResponse>({
    queryKey: ['job', jobId],
    queryFn: ({ signal }) => apiClient.getJob(jobId!, { signal }),
    enabled: Boolean(jobId) && enabled,
    refetchIntervalInBackground: false,
    refetchOnWindowFocus: true,
    retry: (failureCount, error) => {
      if (failureCount >= 3) return false;
      if (error && typeof error === 'object' && 'retryable' in error) {
        return Boolean((error as { retryable: boolean }).retryable);
      }
      return true;
    },
    refetchInterval: (q) => {
      const data = q.state.data;
      if (data && TERMINAL_STATUSES.has(data.status)) {
        return false;
      }
      if (typeof document !== 'undefined' && document.visibilityState === 'hidden') {
        return false;
      }
      const elapsed = Date.now() - startedAtRef.current;
      return getAdaptivePollInterval(elapsed);
    },
  });

  useEffect(() => {
    if (query.data && onUpdate) {
      onUpdate(query.data);
    }
  }, [query.data, onUpdate]);

  useEffect(() => {
    if (query.error && onError) {
      onError(query.error);
    }
  }, [query.error, onError]);

  return query;
}
