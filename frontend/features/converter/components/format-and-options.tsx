'use client';

import { useId, useMemo } from 'react';
import { ArrowLeftRight, ArrowRight, ArrowUpDown, Info, Pencil } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
import { FormatSelect, type FormatOption } from '@/features/converter/components/format-select';
import type { ConversionOptions, ConverterToolMode } from '@/features/converter/machine';
import { getFileExtension, getMaxSizeMbForPair } from '@/features/converter/validation';
import { getValidTargets, validateConversionOptions } from '@/lib/formats/targets';
import type { FormatPair } from '@/lib/validation/api-schemas';

const IMAGE_TARGETS = new Set(['jpg', 'jpeg', 'png', 'webp', 'avif', 'heic', 'heif', 'bmp', 'tiff', 'ico', 'gif']);
const LOSSY_IMAGE_TARGETS = new Set(['jpg', 'jpeg', 'webp', 'avif', 'heic', 'heif']);

export interface FormatAndOptionsProps {
  files: File[];
  sourceFormat: string;
  isSourceLocked?: boolean;
  formats: FormatPair[];
  formatsLoading?: boolean;
  formatsError?: boolean;
  targetFormat: string;
  options: ConversionOptions;
  disabled?: boolean;
  hideFormatSelectors?: boolean;
  hideSourceSelector?: boolean;
  allowedTargets?: string[];
  toolMode?: ConverterToolMode;
  canConvert?: boolean;
  canSwap?: boolean;
  swapDisabledReason?: string;
  onSourceChange: (source: string) => void;
  onUnlockSource?: () => void;
  onTargetChange: (target: string) => void;
  onSwapFormats?: () => void;
  onOptionsChange: (options: Partial<ConversionOptions>) => void;
  onRetryFormats?: () => void;
  onConvert?: () => void;
}

export function FormatAndOptions({
  files,
  sourceFormat,
  isSourceLocked = false,
  formats,
  formatsLoading = false,
  formatsError = false,
  targetFormat,
  options,
  disabled = false,
  hideFormatSelectors = false,
  hideSourceSelector = false,
  allowedTargets,
  toolMode = 'default',
  canConvert = false,
  canSwap = false,
  swapDisabledReason = '',
  onSourceChange,
  onUnlockSource,
  onTargetChange,
  onSwapFormats,
  onOptionsChange,
  onRetryFormats,
  onConvert,
}: FormatAndOptionsProps) {
  const sourceSelectId = useId();
  const targetSelectId = useId();
  const qualityInputId = useId();
  const widthInputId = useId();
  const heightInputId = useId();
  const pageRangeInputId = useId();
  const angleSelectId = useId();
  const presetSelectId = useId();
  const pdfActionSelectId = useId();
  const passwordInputId = useId();

  const activeSource = sourceFormat || (files[0] ? getFileExtension(files[0].name) : '');

  const allSources = useMemo(
    () => Array.from(new Set(formats.map((f) => f.source.toLowerCase()))).sort(),
    [formats],
  );

  const allTargets = useMemo(() => {
    const base = Array.from(new Set(formats.map((f) => f.target.toLowerCase()))).sort();
    if (!allowedTargets || allowedTargets.length === 0) return base;
    const allowedSet = new Set(allowedTargets.map((t) => t.toLowerCase()));
    return base.filter((t) => allowedSet.has(t));
  }, [formats, allowedTargets]);

  const sourceOptions: FormatOption[] = useMemo(() => {
    const filterByTarget = Boolean(targetFormat && !activeSource);
    return allSources.map((src) => {
      const supportedForTarget =
        !filterByTarget ||
        formats.some(
          (f) =>
            f.source.toLowerCase() === src &&
            f.target.toLowerCase() === targetFormat.toLowerCase(),
        );
      return {
        value: src,
        disabled: !supportedForTarget,
        disabledReason: !supportedForTarget
          ? `Cannot convert to ${targetFormat.toUpperCase()}`
          : undefined,
      };
    });
  }, [allSources, formats, targetFormat, activeSource]);

  const targetOptions: FormatOption[] = useMemo(() => {
    const validForSource = activeSource ? getValidTargets(activeSource, formats) : [];
    const validMap = new Map(validForSource.map((p) => [p.target.toLowerCase(), p]));

    return allTargets
      .filter((tgt) => !(hideSourceSelector && activeSource && tgt === activeSource.toLowerCase()))
      .map((tgt) => {
        if (!activeSource) {
          const anyPair = formats.find((f) => f.target.toLowerCase() === tgt);
          return {
            value: tgt,
            bestEffort: anyPair?.best_effort,
            maxSizeMb: anyPair?.max_size_mb,
          };
        }
        const pair = validMap.get(tgt);
        return {
          value: tgt,
          disabled: !pair,
          disabledReason: !pair ? `Not supported for ${activeSource.toUpperCase()}` : undefined,
          bestEffort: pair?.best_effort,
          maxSizeMb: pair?.max_size_mb,
        };
      });
  }, [allTargets, activeSource, formats, hideSourceSelector]);

  const selectedPair = activeSource
    ? getValidTargets(activeSource, formats).find(
        (p) => p.target.toLowerCase() === targetFormat.toLowerCase(),
      )
    : undefined;

  const showImageOptions =
    toolMode === 'default' && IMAGE_TARGETS.has(targetFormat.toLowerCase());
  const showQualityInput = LOSSY_IMAGE_TARGETS.has(targetFormat.toLowerCase());
  const showRotateOptions = toolMode === 'rotate-pdf';
  const showCompressOptions = toolMode === 'compress-pdf';
  const showProtectOptions = toolMode === 'protect-pdf';
  const showPdfPageOptions =
    toolMode === 'split-pdf' ||
    (toolMode === 'default' &&
      activeSource === 'pdf' &&
      targetFormat.toLowerCase() === 'pdf' &&
      files.length <= 1);
  const maxMb = activeSource ? getMaxSizeMbForPair(activeSource, selectedPair) : null;

  const optionsValidation = validateConversionOptions({
    quality: options.quality,
    pageRange: options.pageRange,
  });
  const passwordMissing =
    showProtectOptions &&
    (options.pdfAction ?? 'protect') === 'protect' &&
    !(options.password && options.password.length > 0);
  const allOptionsValid = optionsValidation.valid && !passwordMissing;

  if (formatsLoading) {
    return (
      <div
        aria-label="Loading supported formats"
        className="space-y-3 rounded-card border border-border bg-bg p-4 sm:p-5"
      >
        <Skeleton className="h-4 w-24" />
        <Skeleton className="h-11 w-full" />
      </div>
    );
  }

  return (
    <div className="space-y-4 rounded-card border border-border bg-bg p-4 sm:p-5">
      {!hideFormatSelectors ? (
        <div className="flex flex-col gap-3 sm:flex-row sm:items-end">
          {!hideSourceSelector && (
            <>
              <div className="min-w-0 flex-1 space-y-1.5">
                <div className="flex items-center justify-between gap-2">
                  <label htmlFor={sourceSelectId} className="block text-sm font-medium text-text">
                    From
                  </label>
                  {isSourceLocked && onUnlockSource && (
                    <button
                      type="button"
                      onClick={onUnlockSource}
                      className="inline-flex items-center gap-1 rounded-control px-1.5 py-0.5 text-xs font-medium text-primary-text hover:underline"
                    >
                      <Pencil className="h-3 w-3" strokeWidth={1.75} aria-hidden="true" />
                      Edit
                    </button>
                  )}
                </div>
                <FormatSelect
                  id={sourceSelectId}
                  label="From"
                  placeholder="Any format"
                  value={activeSource}
                  options={sourceOptions}
                  disabled={disabled || isSourceLocked}
                  loading={formatsLoading}
                  error={formatsError}
                  onRetry={onRetryFormats}
                  onChange={onSourceChange}
                />
              </div>

              <div className="flex justify-center sm:pb-0">
                <Button
                  type="button"
                  variant="outline"
                  size="icon"
                  disabled={disabled || !canSwap}
                  onClick={onSwapFormats}
                  title={swapDisabledReason || 'Swap source and target formats'}
                  aria-label={swapDisabledReason || 'Swap source and target formats'}
                >
                  <ArrowLeftRight className="hidden h-4 w-4 sm:block" strokeWidth={1.75} aria-hidden="true" />
                  <ArrowUpDown className="h-4 w-4 sm:hidden" strokeWidth={1.75} aria-hidden="true" />
                </Button>
              </div>
            </>
          )}

          <div className="min-w-0 flex-1 space-y-1.5">
            <label htmlFor={targetSelectId} className="block text-sm font-medium text-text">
              Convert to
            </label>
            <FormatSelect
              id={targetSelectId}
              label="Convert to"
              placeholder="Select target"
              value={targetFormat}
              options={targetOptions}
              disabled={disabled}
              loading={formatsLoading}
              error={formatsError}
              onRetry={onRetryFormats}
              onChange={onTargetChange}
            />
          </div>

          {onConvert && (
            <div className="sm:shrink-0">
              <Button
                type="button"
                disabled={disabled || !canConvert || !allOptionsValid}
                onClick={onConvert}
                title={!canConvert ? 'Add a file and choose a target format first' : undefined}
                className="w-full sm:w-auto sm:min-w-[144px]"
              >
                Convert file
                <ArrowRight className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
              </Button>
            </div>
          )}
        </div>
      ) : (
        onConvert && (
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex flex-wrap items-center gap-2 text-xs text-text-muted">
              {maxMb !== null && (
                <span className="rounded-pill border border-border bg-surface px-3 py-1 font-mono">
                  Max {maxMb} MB
                </span>
              )}
              {selectedPair?.best_effort && (
                <span className="inline-flex items-center gap-1 rounded-pill bg-status-warning-tint px-3 py-1 font-medium text-status-warning">
                  <Info className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
                  Best-effort
                </span>
              )}
              {files.length === 0 && <span>Select a file above to enable conversion.</span>}
            </div>
            <Button
              type="button"
              disabled={disabled || !canConvert || !optionsValidation.valid}
              onClick={onConvert}
              title={!canConvert ? 'Add a file first' : undefined}
              className="w-full sm:w-auto sm:min-w-[144px]"
            >
              Convert file
              <ArrowRight className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
            </Button>
          </div>
        )
      )}

      {!hideFormatSelectors && (maxMb !== null || selectedPair?.best_effort || files.length === 0) && (
        <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-text-muted">
          <div className="flex flex-wrap items-center gap-2">
            {maxMb !== null && (
              <span className="rounded-pill border border-border bg-surface px-3 py-1 font-mono">
                Max {maxMb} MB
              </span>
            )}
            {selectedPair?.best_effort && (
              <span className="inline-flex items-center gap-1 rounded-pill bg-status-warning-tint px-3 py-1 font-medium text-status-warning">
                <Info className="h-3.5 w-3.5" strokeWidth={1.75} aria-hidden="true" />
                Best-effort
              </span>
            )}
          </div>
          {files.length === 0 && (
            <span>Select a file above to enable conversion.</span>
          )}
        </div>
      )}

      {showImageOptions && (
        <div className="grid grid-cols-1 gap-4 border-t border-border pt-4 sm:grid-cols-3">
          {showQualityInput && (
            <div className="space-y-1.5">
              <label htmlFor={qualityInputId} className="block text-sm font-medium text-text">
                Quality (1–100)
              </label>
              <input
                id={qualityInputId}
                type="number"
                min={1}
                max={100}
                disabled={disabled}
                placeholder="85"
                value={options.quality ?? ''}
                onChange={(e) => {
                  const val = e.target.value ? Number(e.target.value) : undefined;
                  onOptionsChange({ quality: val });
                }}
                className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 font-mono text-sm text-text"
              />
              {optionsValidation.qualityError ? (
                <p className="text-xs text-status-error">{optionsValidation.qualityError}</p>
              ) : (
                <p className="text-xs text-text-muted">Higher keeps more detail; 85 is balanced.</p>
              )}
            </div>
          )}

          <div className="space-y-1.5">
            <label htmlFor={widthInputId} className="block text-sm font-medium text-text">
              Max width (px)
            </label>
            <input
              id={widthInputId}
              type="number"
              min={1}
              disabled={disabled}
              placeholder="Original"
              value={options.width ?? ''}
              onChange={(e) => {
                const val = e.target.value ? Number(e.target.value) : undefined;
                onOptionsChange({ width: val });
              }}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 font-mono text-sm text-text"
            />
            <p className="text-xs text-text-muted">Leave blank to keep original width.</p>
          </div>

          <div className="space-y-1.5">
            <label htmlFor={heightInputId} className="block text-sm font-medium text-text">
              Max height (px)
            </label>
            <input
              id={heightInputId}
              type="number"
              min={1}
              disabled={disabled}
              placeholder="Original"
              value={options.height ?? ''}
              onChange={(e) => {
                const val = e.target.value ? Number(e.target.value) : undefined;
                onOptionsChange({ height: val });
              }}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 font-mono text-sm text-text"
            />
            <p className="text-xs text-text-muted">Scales proportionally inside bounds.</p>
          </div>
        </div>
      )}

      {showRotateOptions && (
        <div className="grid grid-cols-1 gap-4 border-t border-border pt-4 sm:grid-cols-2">
          <div className="space-y-1.5">
            <label htmlFor={angleSelectId} className="block text-sm font-medium text-text">
              Rotation angle
            </label>
            <select
              id={angleSelectId}
              disabled={disabled}
              value={options.angle ?? 90}
              onChange={(e) => onOptionsChange({ angle: Number(e.target.value) as 90 | 180 | 270 })}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 text-sm text-text"
            >
              <option value={90}>90° clockwise</option>
              <option value={180}>180° (upside down)</option>
              <option value={270}>270° (90° counter-clockwise)</option>
            </select>
          </div>

          <div className="space-y-1.5">
            <label htmlFor={pageRangeInputId} className="block text-sm font-medium text-text">
              Pages to rotate (optional)
            </label>
            <input
              id={pageRangeInputId}
              type="text"
              disabled={disabled}
              placeholder="e.g. 1-3, 5 (blank = all)"
              value={options.pageRange ?? ''}
              onChange={(e) => onOptionsChange({ pageRange: e.target.value })}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 font-mono text-sm text-text"
            />
            {optionsValidation.pageRangeError && (
              <p className="text-xs text-status-error">{optionsValidation.pageRangeError}</p>
            )}
          </div>
        </div>
      )}

      {showCompressOptions && (
        <div className="border-t border-border pt-4">
          <div className="max-w-xs space-y-1.5">
            <label htmlFor={presetSelectId} className="block text-sm font-medium text-text">
              Compression level
            </label>
            <select
              id={presetSelectId}
              disabled={disabled}
              value={options.preset ?? 'ebook'}
              onChange={(e) =>
                onOptionsChange({ preset: e.target.value as 'screen' | 'ebook' | 'printer' })
              }
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 text-sm text-text"
            >
              <option value="screen">Strong (smallest file)</option>
              <option value="ebook">Balanced (recommended)</option>
              <option value="printer">Light (high quality)</option>
            </select>
          </div>
        </div>
      )}

      {showProtectOptions && (
        <div className="grid grid-cols-1 gap-4 border-t border-border pt-4 sm:grid-cols-2">
          <div className="space-y-1.5">
            <label htmlFor={pdfActionSelectId} className="block text-sm font-medium text-text">
              Action
            </label>
            <select
              id={pdfActionSelectId}
              disabled={disabled}
              value={options.pdfAction ?? 'protect'}
              onChange={(e) =>
                onOptionsChange({ pdfAction: e.target.value as 'protect' | 'unlock' })
              }
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 text-sm text-text"
            >
              <option value="protect">Protect PDF (add password)</option>
              <option value="unlock">Unlock PDF (remove password)</option>
            </select>
          </div>

          <div className="space-y-1.5">
            <label htmlFor={passwordInputId} className="block text-sm font-medium text-text">
              Password
            </label>
            <input
              id={passwordInputId}
              type="password"
              disabled={disabled}
              placeholder="Enter PDF password"
              value={options.password ?? ''}
              onChange={(e) => onOptionsChange({ password: e.target.value })}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 text-sm text-text"
            />
            {passwordMissing && (
              <p className="text-xs text-status-error">Enter a password to protect this PDF.</p>
            )}
          </div>
        </div>
      )}

      {showPdfPageOptions && (
        <div className="border-t border-border pt-4">
          <div className="max-w-xs space-y-1.5">
            <label htmlFor={pageRangeInputId} className="block text-sm font-medium text-text">
              Page range (optional)
            </label>
            <input
              id={pageRangeInputId}
              type="text"
              disabled={disabled}
              placeholder="e.g. 1-3, 5"
              value={options.pageRange ?? ''}
              onChange={(e) => onOptionsChange({ pageRange: e.target.value })}
              className="min-h-[44px] w-full rounded-control border border-border bg-surface px-3 py-2 font-mono text-sm text-text"
            />
            {optionsValidation.pageRangeError ? (
              <p className="text-xs text-status-error">{optionsValidation.pageRangeError}</p>
            ) : (
              <p className="text-xs text-text-muted">Leave blank to include all pages.</p>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
