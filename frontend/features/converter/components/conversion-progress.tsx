'use client';

import { useEffect, useState } from 'react';
import {
  Check,
  Clock,
  Cog,
  FileCheck2,
  Loader2,
  RefreshCw,
  Upload,
  X,
} from 'lucide-react';
import { Button } from '@/components/ui/button';
import type { ConverterState } from '@/features/converter/machine';
import { formatBytes } from '@/features/converter/validation';
import { cn } from '@/lib/utils';

const PIPELINE_STEPS = [
  { key: 'upload', label: 'Upload', icon: Upload },
  { key: 'queue', label: 'In queue', icon: Clock },
  { key: 'convert', label: 'Converting', icon: Cog },
  { key: 'ready', label: 'Ready', icon: FileCheck2 },
] as const;

export interface ConversionProgressProps {
  state: ConverterState;
  slowThresholdSeconds?: number;
  onRetryNow: () => void;
  onCancel: () => void;
}

function getActiveStageIndex(status: ConverterState['status']): number {
  switch (status) {
    case 'validating':
    case 'waking_server':
    case 'uploading':
      return 0;
    case 'creating_job':
    case 'queued':
      return 1;
    case 'processing':
      return 2;
    case 'done':
      return 3;
    default:
      return -1;
  }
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
          <div className="flex items-center gap-3">
            <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-control bg-bg text-status-warning">
              <Clock className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
            </span>
            <div className="space-y-0.5">
              <p className="font-heading text-sm font-semibold text-text">
                Server is busy, retrying in{' '}
                <span className="font-mono tabular-nums">{state.busyRetrySeconds}s</span>
              </p>
              <p className="text-xs text-text-muted">
                The worker queue is temporarily full. Automatic retry is scheduled.
              </p>
            </div>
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

  const stageMeta = (() => {
    switch (state.status) {
      case 'validating':
        return {
          title: 'Checking file details',
          subtitle: 'Verifying format and size limits before upload.',
        };
      case 'waking_server':
        return {
          title: 'Waking up the server',
          subtitle: 'This can take up to a minute on a cold start.',
        };
      case 'uploading':
        return {
          title: 'Uploading file',
          subtitle: 'Sending directly to encrypted object storage.',
        };
      case 'creating_job':
        return {
          title: 'Starting conversion job',
          subtitle: 'Registering your file with the conversion queue.',
        };
      case 'queued':
        return {
          title: 'In queue',
          subtitle: 'Waiting for the next available worker.',
        };
      case 'processing':
        return {
          title: 'Converting file',
          subtitle: 'Processing your file now.',
        };
      default:
        return null;
    }
  })();

  if (!stageMeta) return null;

  const isUploading = state.status === 'uploading';
  const activeIndex = getActiveStageIndex(state.status);

  return (
    <div
      role="status"
      aria-live="polite"
      className="space-y-5 rounded-card border border-border bg-bg p-5 sm:p-6"
    >
      {/* Header row */}
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="flex items-start gap-3">
          <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-control bg-primary-tint text-primary-text">
            <Loader2
              className="h-5 w-5 animate-spin motion-reduce:animate-none"
              strokeWidth={1.75}
              aria-hidden="true"
            />
          </span>
          <div className="space-y-0.5">
            <p className="font-heading text-base font-semibold text-text">{stageMeta.title}</p>
            <p className="text-sm text-text-muted">{stageMeta.subtitle}</p>
          </div>
        </div>

        <Button type="button" variant="outline" size="sm" onClick={onCancel}>
          <X className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
          Cancel
        </Button>
      </div>

      {/* Pipeline stepper */}
      <ol
        aria-label="Conversion progress steps"
        className="grid grid-cols-2 gap-2 sm:grid-cols-4"
      >
        {PIPELINE_STEPS.map((step, index) => {
          const isDone = index < activeIndex;
          const isActive = index === activeIndex;
          const StepIcon = step.icon;

          return (
            <li
              key={step.key}
              aria-current={isActive ? 'step' : undefined}
              className={cn(
                'flex items-center gap-2.5 rounded-control border px-3 py-2.5 text-xs font-medium transition-colors duration-150',
                isActive
                  ? 'border-primary bg-primary-tint text-primary-text'
                  : isDone
                    ? 'border-border bg-status-success-tint text-status-success'
                    : 'border-border bg-surface text-text-muted',
              )}
            >
              <span
                className={cn(
                  'flex h-6 w-6 shrink-0 items-center justify-center rounded-pill',
                  isActive
                    ? 'bg-primary text-primary-foreground'
                    : isDone
                      ? 'bg-status-success text-primary-foreground'
                      : 'bg-bg text-text-muted',
                )}
              >
                {isDone ? (
                  <Check className="h-3.5 w-3.5" strokeWidth={2} aria-hidden="true" />
                ) : (
                  <StepIcon className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
                )}
              </span>
              <span className="truncate">{step.label}</span>
            </li>
          );
        })}
      </ol>

      {/* Upload determinate progress bar */}
      {isUploading && (
        <div className="space-y-2">
          <div
            role="progressbar"
            aria-label="File upload progress"
            aria-valuemin={0}
            aria-valuemax={100}
            aria-valuenow={state.uploadPercent}
            className="h-2 w-full overflow-hidden rounded-pill bg-surface"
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

      {/* Footer metadata & free-tier honesty note */}
      {isJobStage && (
        <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-3 text-xs text-text-muted">
          <span>
            {elapsedSeconds >= slowThresholdSeconds
              ? 'Taking longer than usual on the free-tier worker. You can keep waiting or cancel.'
              : 'Free-tier conversions typically take 10–45 seconds.'}
          </span>
          <div className="flex items-center gap-3 font-mono tabular-nums">
            {state.jobId && <span>ID: {state.jobId.slice(0, 8)}</span>}
            <span>Elapsed: {elapsedSeconds}s</span>
          </div>
        </div>
      )}
    </div>
  );
}
