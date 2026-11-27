'use client';

import { useCallback, useEffect, useReducer, useRef } from 'react';
import { apiClient } from '@/lib/api/client';
import { isAppError, normalizeUnknownError } from '@/lib/api/errors';
import { uploadFileToSignedUrl } from '@/lib/api/upload';
import {
  detectFileFormat,
  groupFilesByFormat,
  type DetectedFile,
} from '@/lib/formats/detect';
import {
  checkFileSizeLimit,
  getClosestSupportedFormats,
  getValidTargets,
  isSourceSupported,
  resolveFormatsList,
} from '@/lib/formats/targets';
import {
  getSavedTargetForSource,
  isReversePairSupported,
  saveTargetForSource,
} from '@/lib/formats/preferences';
import {
  converterReducer,
  initialConverterState,
  type ConversionOptions,
  type ConverterToolMode,
} from '@/features/converter/machine';
import { getFileExtension, validateSelectedFiles } from '@/features/converter/validation';
import { useFormats } from '@/hooks/use-formats';
import { useJobPolling } from '@/hooks/use-job-polling';
import type { JobResponse } from '@/lib/validation/api-schemas';

const STORAGE_KEY = 'convertly.activeJobId';

export interface UseConverterOptions {
  defaultSource?: string;
  defaultTarget?: string;
  allowMultiFile?: boolean;
  toolMode?: ConverterToolMode;
  allowedSources?: string[];
  allowedTargets?: string[];
}

/**
 * Orchestrates the end-to-end file conversion and merge workflow:
 * file-first and format-first entry modes, client validation, signed direct upload,
 * 429/503 Retry-After countdown & auto-retry, adaptive job polling, and refresh recovery.
 */
export function useConverter({
  defaultSource,
  defaultTarget,
  allowMultiFile = false,
  toolMode = 'default',
  allowedSources,
  allowedTargets,
}: UseConverterOptions = {}) {
  const [state, dispatch] = useReducer(converterReducer, initialConverterState);
  const formatsQuery = useFormats();
  const formats = resolveFormatsList(formatsQuery.data);

  const abortControllerRef = useRef<AbortController | null>(null);
  const isSubmittingRef = useRef(false);

  // Restore active job or ?from=&to= selection from URL / localStorage on mount
  useEffect(() => {
    if (typeof window === 'undefined') return;
    const params = new URLSearchParams(window.location.search);
    const urlJobId = params.get('job');
    const savedJobId = window.localStorage.getItem(STORAGE_KEY);
    const jobToRestore = urlJobId || savedJobId;
    if (jobToRestore && state.status === 'idle') {
      dispatch({ type: 'RESTORE_JOB', jobId: jobToRestore });
      return;
    }

    const urlFrom = params.get('from')?.toLowerCase();
    const urlTo = params.get('to')?.toLowerCase();
    const initialFrom = urlFrom || defaultSource?.toLowerCase() || '';
    const initialTo = urlTo || defaultTarget?.toLowerCase() || '';

    if (initialFrom) {
      const validTargets = getValidTargets(initialFrom, formats);
      const saved = getSavedTargetForSource(initialFrom);
      const chosenTo =
        initialTo && validTargets.some((t) => t.target.toLowerCase() === initialTo)
          ? initialTo
          : saved && validTargets.some((t) => t.target.toLowerCase() === saved)
            ? saved
            : validTargets[0]?.target.toLowerCase() ?? initialTo;
      dispatch({
        type: 'SET_SOURCE_FORMAT',
        sourceFormat: initialFrom,
        defaultTarget: chosenTo,
      });
    } else if (initialTo) {
      dispatch({ type: 'SET_TARGET_FORMAT', targetFormat: initialTo });
    }
    // Only run on initial mount
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Sync ?from=&to= URL search params when format selection changes
  useEffect(() => {
    if (typeof window === 'undefined') return;
    const url = new URL(window.location.href);
    let changed = false;

    if (state.sourceFormat) {
      if (url.searchParams.get('from') !== state.sourceFormat) {
        url.searchParams.set('from', state.sourceFormat);
        changed = true;
      }
    } else if (url.searchParams.has('from')) {
      url.searchParams.delete('from');
      changed = true;
    }

    if (state.targetFormat) {
      if (url.searchParams.get('to') !== state.targetFormat) {
        url.searchParams.set('to', state.targetFormat);
        changed = true;
      }
    } else if (url.searchParams.has('to')) {
      url.searchParams.delete('to');
      changed = true;
    }

    if (changed) {
      window.history.replaceState({}, '', url.toString());
    }
  }, [state.sourceFormat, state.targetFormat]);

  // Persist or clear jobId in localStorage and URL
  useEffect(() => {
    if (typeof window === 'undefined') return;
    const active = state.status === 'queued' || state.status === 'processing';
    if (state.jobId && active) {
      window.localStorage.setItem(STORAGE_KEY, state.jobId);
      const url = new URL(window.location.href);
      if (url.searchParams.get('job') !== state.jobId) {
        url.searchParams.set('job', state.jobId);
        window.history.replaceState({}, '', url.toString());
      }
    } else if (
      state.status === 'idle' ||
      state.status === 'done' ||
      state.status === 'failed' ||
      state.status === 'expired' ||
      state.status === 'cancelled'
    ) {
      window.localStorage.removeItem(STORAGE_KEY);
      const url = new URL(window.location.href);
      if (url.searchParams.has('job')) {
        url.searchParams.delete('job');
        window.history.replaceState({}, '', url.toString());
      }
    }
  }, [state.jobId, state.status]);

  // Sync default targetFormat once /formats loads if a file was already selected
  useEffect(() => {
    if (state.files.length === 0 || state.targetFormat || formats.length === 0) return;
    const firstExt = state.sourceFormat || getFileExtension(state.files[0]!.name);
    const validTargets = getValidTargets(firstExt, formats);
    if (validTargets.length === 0) return;
    const chosenTarget =
      defaultTarget && validTargets.some((t) => t.target.toLowerCase() === defaultTarget.toLowerCase())
        ? defaultTarget.toLowerCase()
        : validTargets[0]!.target.toLowerCase();
    dispatch({ type: 'SET_TARGET_FORMAT', targetFormat: chosenTarget });
  }, [formats, state.files, state.sourceFormat, state.targetFormat, defaultTarget]);

  // Abort any in-flight upload/request on unmount
  useEffect(() => {
    return () => {
      abortControllerRef.current?.abort();
    };
  }, []);

  const handleJobUpdate = useCallback((job: JobResponse) => {
    dispatch({ type: 'JOB_UPDATED', job });
  }, []);

  const handleJobPollError = useCallback((err: unknown) => {
    const appError = normalizeUnknownError(err);
    if (appError.code !== 'ABORTED') {
      dispatch({ type: 'CONVERSION_FAILED', error: appError });
    }
  }, []);

  const shouldPoll = state.status === 'queued' || state.status === 'processing';
  useJobPolling({
    jobId: state.jobId,
    enabled: shouldPoll,
    onUpdate: handleJobUpdate,
    onError: handleJobPollError,
  });

  const evaluateDetectedFiles = useCallback(
    (detected: DetectedFile[]) => {
      const groups = groupFilesByFormat(detected);

      if (groups.length > 1) {
        dispatch({
          type: 'FILES_SELECTED',
          files: detected.map((d) => d.file),
          detectedFiles: detected,
          mixedGroups: groups,
          sourceFormat: '',
          defaultTarget: '',
        });
        return;
      }

      const sourceExt = groups[0]?.format ?? '';
      const validTargets = getValidTargets(sourceExt, formats).filter(
        (t) => !allowedTargets || allowedTargets.includes(t.target.toLowerCase()),
      );
      const savedTarget = getSavedTargetForSource(sourceExt);
      const chosenTarget =
        state.targetFormat &&
        validTargets.some((t) => t.target.toLowerCase() === state.targetFormat.toLowerCase())
          ? state.targetFormat.toLowerCase()
          : defaultTarget &&
              validTargets.some((t) => t.target.toLowerCase() === defaultTarget.toLowerCase())
            ? defaultTarget.toLowerCase()
            : savedTarget &&
                validTargets.some((t) => t.target.toLowerCase() === savedTarget.toLowerCase())
              ? savedTarget
              : validTargets[0]?.target.toLowerCase() ?? defaultTarget ?? '';

      let validationMessage: string | null = null;
      let closestFormats: string[] = [];

      if (
        allowedSources &&
        allowedSources.length > 0 &&
        (!sourceExt || !allowedSources.includes(sourceExt.toLowerCase()))
      ) {
        validationMessage = `This tool supports ${allowedSources
          .map((s) => s.toUpperCase())
          .join(', ')} files.`;
      } else if (!sourceExt || !isSourceSupported(sourceExt, formats)) {
        validationMessage = sourceExt
          ? `${sourceExt.toUpperCase()} is not a supported source format.`
          : `"${detected[0]?.file.name ?? 'File'}" has no file extension and could not be identified.`;
        closestFormats = getClosestSupportedFormats(sourceExt, formats);
      } else {
        for (const item of detected) {
          const check = checkFileSizeLimit(item.file, sourceExt, formats, chosenTarget);
          if (!check.valid && check.message) {
            validationMessage = check.message;
            break;
          }
        }
      }

      dispatch({
        type: 'FILES_SELECTED',
        files: detected.map((d) => d.file),
        detectedFiles: detected,
        mixedGroups: null,
        sourceFormat: sourceExt,
        defaultTarget: chosenTarget,
        validationMessage,
        closestFormats,
      });
    },
    [formats, defaultTarget, allowedSources, allowedTargets, state.targetFormat],
  );

  const selectFiles = useCallback(
    async (files: File[]) => {
      if (files.length === 0) return;
      const detected = await Promise.all(files.map(detectFileFormat));

      // Format-first guard: if user picked From before adding a file, reject mismatched drops
      if (state.files.length === 0 && state.sourceFormat) {
        const expected = state.sourceFormat.toLowerCase();
        const mismatched = detected.find((d) => d.effectiveFormat.toLowerCase() !== expected);
        if (mismatched) {
          const actualLabel = mismatched.effectiveFormat
            ? mismatched.effectiveFormat.toUpperCase()
            : 'unknown';
          dispatch({
            type: 'VALIDATION_FAILED',
            message: `Expected a ${expected.toUpperCase()} file. You dropped a ${actualLabel} file.`,
          });
          return;
        }
      }

      evaluateDetectedFiles(detected);
    },
    [evaluateDetectedFiles, state.files.length, state.sourceFormat],
  );

  const selectFileGroup = useCallback(
    (format: string) => {
      const matching = state.detectedFiles.filter(
        (d) => (d.effectiveFormat || 'unknown') === format,
      );
      if (matching.length > 0) {
        evaluateDetectedFiles(matching);
      }
    },
    [state.detectedFiles, evaluateDetectedFiles],
  );

  const resolveMismatch = useCallback(
    (index: number, detectedFormat: string) => {
      const validTargets = getValidTargets(detectedFormat, formats);
      const chosenTarget =
        defaultTarget && validTargets.some((t) => t.target.toLowerCase() === defaultTarget.toLowerCase())
          ? defaultTarget.toLowerCase()
          : validTargets[0]?.target.toLowerCase() ?? '';
      dispatch({
        type: 'OVERRIDE_DETECTED_FORMAT',
        index,
        format: detectedFormat,
        defaultTarget: chosenTarget,
      });
    },
    [formats, defaultTarget, allowedSources, allowedTargets, state.targetFormat],
  );

  const reorderFiles = useCallback((fromIndex: number, toIndex: number) => {
    dispatch({ type: 'REORDER_FILES', fromIndex, toIndex });
  }, []);

  const removeFile = useCallback((index: number) => {
    dispatch({ type: 'REMOVE_FILE', index });
  }, []);

  const setSourceFormat = useCallback(
    (sourceFormat: string) => {
      const normalized = sourceFormat.toLowerCase();
      const validTargets = getValidTargets(normalized, formats);
      const saved = getSavedTargetForSource(normalized);
      const nextTarget =
        state.targetFormat &&
        validTargets.some((t) => t.target.toLowerCase() === state.targetFormat.toLowerCase())
          ? state.targetFormat.toLowerCase()
          : saved && validTargets.some((t) => t.target.toLowerCase() === saved)
            ? saved
            : validTargets[0]?.target.toLowerCase() ?? '';

      dispatch({
        type: 'SET_SOURCE_FORMAT',
        sourceFormat: normalized,
        defaultTarget: nextTarget,
      });
    },
    [formats, state.targetFormat],
  );

  const setTargetFormat = useCallback(
    (targetFormat: string) => {
      const normalized = targetFormat.toLowerCase();
      dispatch({ type: 'SET_TARGET_FORMAT', targetFormat: normalized });
      if (state.sourceFormat) {
        saveTargetForSource(state.sourceFormat, normalized);
      }
    },
    [state.sourceFormat],
  );

  const unlockSource = useCallback(() => {
    dispatch({ type: 'UNLOCK_SOURCE' });
  }, []);

  const canSwap = isReversePairSupported(state.sourceFormat, state.targetFormat, formats);
  const swapDisabledReason = !state.sourceFormat || !state.targetFormat
    ? 'Select both source and target formats to swap'
    : !canSwap
      ? `Converting ${state.targetFormat.toUpperCase()} to ${state.sourceFormat.toUpperCase()} is not supported`
      : '';

  const swapFormats = useCallback(() => {
    if (!canSwap) return;
    saveTargetForSource(state.targetFormat, state.sourceFormat);
    dispatch({ type: 'SWAP_FORMATS' });
  }, [canSwap, state.sourceFormat, state.targetFormat]);

  const setOptions = useCallback((options: Partial<ConversionOptions>) => {
    dispatch({ type: 'SET_OPTIONS', options });
  }, []);

  const cancel = useCallback(() => {
    abortControllerRef.current?.abort();
    abortControllerRef.current = null;
    isSubmittingRef.current = false;
    dispatch({ type: 'CANCEL' });
  }, []);

  const reset = useCallback(() => {
    abortControllerRef.current?.abort();
    abortControllerRef.current = null;
    isSubmittingRef.current = false;
    dispatch({ type: 'RESET' });
  }, []);

  const startConversion = useCallback(async () => {
    if (isSubmittingRef.current) return;
    isSubmittingRef.current = true;

    dispatch({ type: 'START_VALIDATION' });

    const validation = validateSelectedFiles({
      files: state.files,
      targetFormat: state.targetFormat,
      formats,
      allowMultiFile,
    });

    if (!validation.valid) {
      isSubmittingRef.current = false;
      dispatch({ type: 'VALIDATION_FAILED', message: validation.message });
      return;
    }

    const controller = new AbortController();
    abortControllerRef.current = controller;

    try {
      const totalBytes = state.files.reduce((sum, f) => sum + f.size, 0);
      dispatch({
        type: 'UPLOAD_STARTED',
        totalBytes,
        isBestEffort: Boolean(validation.matchedPair?.best_effort),
      });

      const uploadedPaths: string[] = [];
      let uploadedBytesBeforeCurrent = 0;

      for (const file of state.files) {
        const signed = await apiClient.signUpload(
          { filename: file.name, size_bytes: file.size },
          { signal: controller.signal },
        );

        await uploadFileToSignedUrl({
          uploadUrl: signed.upload_url,
          file,
          signal: controller.signal,
          onProgress: ({ loaded }) => {
            const combinedLoaded = uploadedBytesBeforeCurrent + loaded;
            const percent =
              totalBytes > 0 ? Math.min(100, Math.round((combinedLoaded / totalBytes) * 100)) : 0;
            dispatch({
              type: 'UPLOAD_PROGRESS',
              loaded: combinedLoaded,
              total: totalBytes,
              percent,
            });
          },
        });

        uploadedBytesBeforeCurrent += file.size;
        uploadedPaths.push(signed.object_path);
      }

      dispatch({ type: 'CREATING_JOB' });

      const firstFile = state.files[0]!;
      const jobOptions: Record<string, unknown> = {
        ...(state.options.quality !== undefined ? { quality: state.options.quality } : {}),
        ...(state.options.width !== undefined ? { width: state.options.width } : {}),
        ...(state.options.height !== undefined ? { height: state.options.height } : {}),
      };

      if (toolMode === 'rotate-pdf') {
        jobOptions.action = 'rotate';
        jobOptions.angle = state.options.angle ?? 90;
        if (state.options.pageRange?.trim()) {
          jobOptions.pages = state.options.pageRange.trim();
        }
      } else if (toolMode === 'compress-pdf') {
        jobOptions.action = 'compress';
        jobOptions.preset = state.options.preset ?? 'ebook';
      } else if (toolMode === 'protect-pdf') {
        jobOptions.action = state.options.pdfAction ?? 'protect';
        jobOptions.password = state.options.password ?? '';
      } else if (toolMode === 'split-pdf' && state.options.pageRange?.trim()) {
        jobOptions.action = 'extract';
        jobOptions.pages = state.options.pageRange.trim();
      } else if (uploadedPaths.length > 1) {
        jobOptions.action = 'merge';
        jobOptions.extra_input_paths = uploadedPaths.slice(1);
      } else if (state.options.pageRange?.trim()) {
        jobOptions.action = 'extract';
        jobOptions.pages = state.options.pageRange.trim();
      }

      const job = await apiClient.createJob(
        {
          input_path: uploadedPaths[0]!,
          original_filename: firstFile.name,
          size_bytes: firstFile.size,
          target_format: state.targetFormat,
          options: jobOptions,
        },
        { signal: controller.signal },
      );

      dispatch({ type: 'JOB_CREATED', jobId: job.id });
    } catch (err) {
      const appError = normalizeUnknownError(err);
      if (appError.code === 'ABORTED') {
        dispatch({ type: 'CANCEL' });
        return;
      }
      if (isAppError(appError) && (appError.status === 429 || appError.status === 503)) {
        dispatch({
          type: 'RATE_LIMITED',
          retryAfterSeconds: appError.retryAfter ?? 5,
          error: appError,
        });
        return;
      }
      dispatch({ type: 'CONVERSION_FAILED', error: appError });
    } finally {
      isSubmittingRef.current = false;
    }
  }, [state.files, state.targetFormat, state.options, formats, allowMultiFile, toolMode]);

  // Live 1s countdown & automatic retry when rate-limited (429/503)
  useEffect(() => {
    if (state.busyRetrySeconds === null) return;
    if (state.busyRetrySeconds === 0) {
      void startConversion();
      return;
    }
    const timer = setTimeout(() => {
      dispatch({ type: 'TICK_BUSY_RETRY' });
    }, 1000);
    return () => clearTimeout(timer);
  }, [state.busyRetrySeconds, startConversion]);

  return {
    state,
    formats,
    formatsLoading: formatsQuery.isLoading,
    formatsError: formatsQuery.error ? normalizeUnknownError(formatsQuery.error) : null,
    refetchFormats: formatsQuery.refetch,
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
  };
}
