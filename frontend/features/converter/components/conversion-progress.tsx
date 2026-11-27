'use client';

import { useEffect, useState } from 'react';
import { Check, Clock, RefreshCw, X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import type { ConverterState } from '@/features/converter/machine';
import { formatBytes } from '@/features/converter/validation';
import { cn } from '@/lib/utils';

const PROCESSING_STEPS = [
  { key: 'queued', label: 'In queue' },
  { key: 'processing', label: 'Converting' },
  { key: 'preparing', label: 'Preparing download' },
] as const;

export interface ConversionProgressProps {
  state: ConverterState;
  slowThresholdSeconds?: number;
  onRetryNow: () => void;
  onCancel: () => void;
}

export function ConversionProgress({
  state,
  slowThresholdSeconds = 45,
  onRetryNow,
  onCancel,
}: ConversionProgressProps) {
  const [elapsedSeconds, setElapsedSeconds] = useState(0);

  const isJobStage =
    state.status === 'creating_job' ||
    state.status === 'queued' ||
    state.status === 'processing';

  useEffect(() => {
    if (!isJobStage || !state.startedAtMs) {
      setElapsedSeconds(0);
      return;
    }

    const update = () => {
      setElapsedSeconds(Math.max(0, Math.floor((Date.now() - state.startedAtMs!) / 1000)));
    };
    update();

    const interval = setInterval(update, 1000);
    return () => clearInterval(interval);
  }, [isJobStage, state.startedAtMs]);

  if (state.busyRetrySeconds !== null) {
    return (
      <div
        role="status"
        aria-live="polite"
        className="space-y-3 rounded-card border border-border bg-status-warning-tint p-4 sm:p-5"
      >
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div className="flex items-center gap-2.5">
            <Clock
              className="h-4 w-4 shrink-0 text-status-warning"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <p className="text-sm font-medium text-text">
              Server is busy, retrying in{' '}
              <span className="font-mono tabular-nums">{state.busyRetrySeconds}s</span>
            </p>
          </div>
          <div className="flex items-center gap-2">
            <Button type="button" variant="outline" size="sm" onClick={onRetryNow}>
              <RefreshCw className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
              Retry now
            </Button>
            <Button type="button" variant="ghost" size="sm" onClick={onCancel}>
              <X className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
              Cancel
            </Button>
          </div>
        </div>
      </div>
    );
  }

  const isUploading = state.status === 'uploading';
  const statusLabel = (() => {
    switch (state.status) {
      case 'validating':
        return 'Checking file details…';
      case 'waking_server':
        return 'Waking up the server, this can take up to a minute…';
      case 'uploading':
        return 'Uploading file…';
      case 'creating_job':
        return 'Starting conversion job…';
      case 'queued':
        return 'In queue, waiting for an available worker…';
      case 'processing':
        return 'Converting file…';
      default:
        return '';
    }
  })();

  if (!statusLabel) return null;

  const activeStepIndex =
    state.status === 'processing' ? 1 : state.status === 'queued' || state.status === 'creating_job' ? 0 : -1;

  return (
    <div
      role="status"
      aria-live="polite"
      className="space-y-4 rounded-card border border-border bg-bg p-4 sm:p-5"
    >
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="space-y-1">
          <p className="font-heading text-sm font-semibold text-text">{statusLabel}</p>
          <div className="flex flex-wrap items-center gap-3 font-mono text-xs tabular-nums text-text-muted">
            {state.jobId && <span>Job ID: {state.jobId}</span>}
            {isJobStage && <span>Elapsed: {elapsedSeconds}s</span>}
          </div>
        </div>
        <Button type="button" variant="outline" size="sm" onClick={onCancel}>
          <X className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
          Cancel
        </Button>
      </div>

      {isUploading && (
        <div className="space-y-2">
          <div
            role="progressbar"
            aria-label="File upload progress"
            aria-valuemin={0}
            aria-valuemax={100}
            aria-valuenow={state.uploadPercent}
            className="h-2.5 w-full overflow-hidden rounded-pill bg-surface"
          >
            <div
              className="h-full rounded-pill bg-primary transition-[width] duration-150"
              style={{ width: `${state.uploadPercent}%` }}
            />
          </div>
          <div className="flex items-center justify-between font-mono text-xs tabular-nums text-text-muted">
            <span>
              {formatBytes(state.uploadLoadedBytes)} / {formatBytes(state.uploadTotalBytes)}
            </span>
            <span>{state.uploadPercent}%</span>
          </div>
        </div>
      )}

      {isJobStage && (
        <div className="space-y-3 border-t border-border pt-3">
          <ol aria-label="Conversion progress steps" className="grid grid-cols-1 gap-2 sm:grid-cols-3">
            {PROCESSING_STEPS.map((step, index) => {
              const isDone = index < activeStepIndex;
              const isActive = index === activeStepIndex;
              return (
                <li
                  key={step.key}
                  className={cn(
                    'flex items-center gap-2 rounded-control border px-3 py-2 text-xs font-medium',
                    isActive
                      ? 'border-primary bg-primary-tint text-primary-text'
                      : isDone
                        ? 'border-border bg-status-success-tint text-status-success'
                        : 'border-border bg-surface text-text-muted',
                  )}
                >
                  {isDone ? (
                    <Check className="h-3.5 w-3.5 shrink-0" strokeWidth={1.75} aria-hidden="true" />
                  ) : (
                    <span
                      aria-hidden="true"
                      className={cn(
                        'h-2 w-2 shrink-0 rounded-full',
                        isActive ? 'bg-primary' : 'bg-text-muted/40',
                      )}
                    />
                  )}
                  <span>{step.label}</span>
                </li>
              );
            })}
          </ol>

          <p className="text-xs text-text-muted">
            {elapsedSeconds >= slowThresholdSeconds
              ? 'This is taking longer than usual on the free-tier worker. You can keep waiting or cancel and try again.'
              : 'Free-tier conversions can take 10–45 seconds depending on file size.'}
          </p>
        </div>
      )}
    </div>
  );
}
