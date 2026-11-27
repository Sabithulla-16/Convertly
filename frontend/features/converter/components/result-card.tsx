'use client';

import { AlertTriangle, CheckCircle2, Download, RotateCcw } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { useToast } from '@/components/ui/toast';
import type { ConverterState } from '@/features/converter/machine';
import { formatBytes, formatExpiryCountdown } from '@/features/converter/validation';

export interface ResultCardProps {
  state: ConverterState;
  onConvertAnother: () => void;
}

export function ResultCard({ state, onConvertAnother }: ResultCardProps) {
  const { showToast } = useToast();
  const job = state.jobResult;
  if (!job || !job.download_url) return null;

  const originalName = state.files[0]?.name;
  const displayFilename =
    job.output_filename ||
    (state.files.length > 1 && state.targetFormat === 'pdf'
      ? 'merged.pdf'
      : originalName && state.targetFormat
        ? `${originalName.replace(/\.[^.]+$/, '')}.${state.targetFormat}`
        : `converted.${state.targetFormat || 'file'}`);

  const expiryText = formatExpiryCountdown(job.expires_at);
  const showBestEffort = state.isBestEffort || state.warnings.length > 0;

  return (
    <div
      role="status"
      aria-live="polite"
      className="space-y-4 rounded-card border border-border bg-bg p-5 sm:p-6"
    >
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="flex items-start gap-3">
          <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-control bg-status-success-tint text-status-success">
            <CheckCircle2 className="h-5 w-5" strokeWidth={1.75} aria-hidden="true" />
          </div>
          <div className="space-y-1">
            <h2 className="font-heading text-base font-semibold text-text">
              Conversion complete
            </h2>
            <p className="font-mono text-sm text-text">{displayFilename}</p>
            <div className="flex flex-wrap items-center gap-3 font-mono text-xs text-text-muted">
              {typeof (job.output_size ?? job.size_bytes) === 'number' && (
                <span>{formatBytes((job.output_size ?? job.size_bytes)!)}</span>
              )}
              <span>Deleted in {expiryText}</span>
            </div>
          </div>
        </div>

        {showBestEffort && (
          <span className="inline-flex items-center gap-1.5 rounded-pill bg-status-warning-tint px-3 py-1 text-xs font-medium text-status-warning">
            <AlertTriangle className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
            Best-effort conversion
          </span>
        )}
      </div>

      {showBestEffort && (
        <p className="rounded-control border border-border bg-surface px-3 py-2 text-xs text-text-muted">
          {state.warnings[0] ??
            'Complex formatting, fonts, or slide layouts may shift slightly in this format pair.'}
        </p>
      )}

      <div className="flex flex-wrap items-center gap-3 pt-1">
        <Button asChild>
          <a
            href={job.download_url}
            download={displayFilename}
            onClick={() => showToast('Download started')}
          >
            <Download className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
            Download file
          </a>
        </Button>
        <Button type="button" variant="outline" onClick={onConvertAnother}>
          <RotateCcw className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
          Convert another
        </Button>
      </div>
    </div>
  );
}
