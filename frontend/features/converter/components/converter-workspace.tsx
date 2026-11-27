'use client';

import Link from 'next/link';
import { AlertCircle, RotateCcw } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { formatBytes } from '@/features/converter/validation';
import type { ConverterToolMode } from '@/features/converter/machine';
import { mapErrorToUI } from '@/lib/api/error-mapper';
import { ConversionProgress } from '@/features/converter/components/conversion-progress';
import { Dropzone } from '@/features/converter/components/dropzone';
import { FormatAndOptions } from '@/features/converter/components/format-and-options';
import { ResultCard } from '@/features/converter/components/result-card';
import { useConverter } from '@/hooks/use-converter';

export interface ConverterWorkspaceProps {
  defaultSource?: string;
  defaultTarget?: string;
  allowMultiFile?: boolean;
  hideFormatSelectors?: boolean;
  hideSourceSelector?: boolean;
  allowedSources?: string[];
  allowedTargets?: string[];
  toolMode?: ConverterToolMode;
}

export function ConverterWorkspace({
  defaultSource,
  defaultTarget,
  allowMultiFile = false,
  hideFormatSelectors = false,
  hideSourceSelector = false,
  allowedSources,
  allowedTargets,
  toolMode = 'default',
}: ConverterWorkspaceProps) {
  const {
    state,
    formats,
    formatsLoading,
    formatsError,
    refetchFormats,
    selectFiles,
    selectFileGroup,
    resolveMismatch,
    reorderFiles,
    removeFile,
    setSourceFormat,
    setTargetFormat,
    unlockSource,
    swapFormats,
    canSwap,
    swapDisabledReason,
    setOptions,
    startConversion,
    cancel,
    reset,
  } = useConverter({
    defaultSource,
    defaultTarget,
    allowMultiFile,
    toolMode,
    allowedSources,
    allowedTargets,
  });

  const isBusy =
    state.status === 'validating' ||
    state.status === 'waking_server' ||
    state.status === 'uploading' ||
    state.status === 'creating_job' ||
    state.status === 'queued' ||
    state.status === 'processing';

  return (
    <section
      aria-label="File converter workspace"
      className="space-y-4 rounded-card border border-border bg-surface p-4 sm:p-6"
    >
      {formatsError && (
        <div
          role="alert"
          className="flex flex-wrap items-center justify-between gap-3 rounded-control border border-border bg-status-error-tint px-4 py-3 text-sm text-text"
        >
          <div className="flex items-center gap-2.5">
            <AlertCircle
              className="h-4 w-4 shrink-0 text-status-error"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <span>Could not load supported formats. Check your connection and retry.</span>
          </div>
          <Button type="button" variant="outline" size="sm" onClick={() => void refetchFormats()}>
            Retry
          </Button>
        </div>
      )}

      {(state.status === 'idle' || state.status === 'selected') && (
        <>
          <Dropzone
            files={state.files}
            detectedFiles={state.detectedFiles}
            expectedSourceFormat={state.sourceFormat || undefined}
            allowMultiFile={allowMultiFile}
            disabled={isBusy}
            onFilesSelected={(f) => void selectFiles(f)}
            onResolveMismatch={resolveMismatch}
            onReorderFiles={reorderFiles}
            onRemoveFile={removeFile}
          />

          {state.mixedGroups && state.mixedGroups.length > 1 && (
            <div
              role="region"
              aria-label="Mixed file types detected"
              className="space-y-3 rounded-card border border-border bg-bg p-4"
            >
              <p className="text-sm font-medium text-text">
                You added mixed file types. Choose which group to convert:
              </p>
              <div className="flex flex-wrap gap-2">
                {state.mixedGroups.map((group) => (
                  <Button
                    key={group.format}
                    type="button"
                    variant="secondary"
                    size="sm"
                    onClick={() => selectFileGroup(group.format)}
                  >
                    {group.files.length} {group.format.toUpperCase()}{' '}
                    {group.files.length === 1 ? 'file' : 'files'} ({formatBytes(group.totalBytes)})
                  </Button>
                ))}
              </div>
            </div>
          )}

          {!state.mixedGroups && (
            <FormatAndOptions
              files={state.files}
              sourceFormat={state.sourceFormat}
              isSourceLocked={state.isSourceLocked}
              formats={formats}
              formatsLoading={formatsLoading}
              formatsError={Boolean(formatsError)}
              targetFormat={state.targetFormat}
              options={state.options}
              disabled={isBusy}
              hideFormatSelectors={hideFormatSelectors}
              hideSourceSelector={hideSourceSelector}
              allowedTargets={allowedTargets}
              toolMode={toolMode}
              canConvert={
                state.files.length > 0 &&
                !state.mixedGroups &&
                !state.validationMessage &&
                Boolean(state.targetFormat)
              }
              canSwap={canSwap}
              swapDisabledReason={swapDisabledReason}
              onSourceChange={setSourceFormat}
              onUnlockSource={unlockSource}
              onTargetChange={setTargetFormat}
              onSwapFormats={swapFormats}
              onOptionsChange={setOptions}
              onRetryFormats={() => void refetchFormats()}
              onConvert={() => void startConversion()}
            />
          )}

          {state.validationMessage && (
            <div
              role="alert"
              className="space-y-2 rounded-control border border-border bg-status-error-tint px-4 py-3 text-sm text-text"
            >
              <div className="flex items-center gap-2.5 font-medium">
                <AlertCircle
                  className="h-4 w-4 shrink-0 text-status-error"
                  strokeWidth={1.75}
                  aria-hidden="true"
                />
                <span>{state.validationMessage}</span>
              </div>
              {state.closestFormats.length > 0 && (
                <div className="flex flex-wrap items-center gap-2 pl-6 text-xs text-text-muted">
                  <span>Closest supported formats:</span>
                  {state.closestFormats.map((fmt) => (
                    <span
                      key={fmt}
                      className="rounded-pill border border-border bg-bg px-2.5 py-0.5 font-mono text-text"
                    >
                      {fmt.toUpperCase()}
                    </span>
                  ))}
                  <Link href="/#tools" className="font-medium text-primary-text underline">
                    Browse all tools
                  </Link>
                </div>
              )}
            </div>
          )}
        </>
      )}

      {isBusy && (
        <ConversionProgress
          state={state}
          onRetryNow={() => void startConversion()}
          onCancel={cancel}
        />
      )}

      {state.status === 'done' && (
        <ResultCard state={state} onConvertAnother={reset} />
      )}

      {(state.status === 'failed' || state.status === 'expired' || state.status === 'cancelled') && (() => {
        const mapped = mapErrorToUI({
          status: state.status,
          error: state.error,
          jobErrorMessage: state.jobResult?.error_message,
          jobId: state.jobId,
        });

        return (
          <div
            role="alert"
            className="space-y-4 rounded-card border border-border bg-bg p-5"
          >
            <div className="flex items-start gap-3">
              <AlertCircle
                className="mt-0.5 h-5 w-5 shrink-0 text-status-error"
                strokeWidth={1.75}
                aria-hidden="true"
              />
              <div className="space-y-1">
                <h2 className="font-heading text-base font-semibold text-text">
                  {mapped.title}
                </h2>
                <p className="text-sm text-text-muted">{mapped.description}</p>
                {mapped.requestId && (
                  <p className="font-mono text-xs text-text-muted">
                    Reference: {mapped.requestId}
                  </p>
                )}
              </div>
            </div>
            <div className="flex flex-wrap gap-3">
              {state.files.length > 0 && mapped.canRetrySameFile && (
                <Button type="button" onClick={() => void startConversion()}>
                  <RotateCcw className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
                  {mapped.actionLabel}
                </Button>
              )}
              <Button type="button" variant="outline" onClick={reset}>
                Convert another
              </Button>
            </div>
          </div>
        );
      })()}
    </section>
  );
}
