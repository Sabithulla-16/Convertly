import type { AppError } from '@/lib/api/errors';
import type { DetectedFile, FileFormatGroup } from '@/lib/formats/detect';
import type { JobResponse } from '@/lib/validation/api-schemas';

export type ConversionStateName =
  | 'idle'
  | 'selected'
  | 'validating'
  | 'waking_server'
  | 'uploading'
  | 'creating_job'
  | 'queued'
  | 'processing'
  | 'done'
  | 'failed'
  | 'expired'
  | 'cancelled';

export type ConverterToolMode =
  | 'default'
  | 'merge-pdf'
  | 'split-pdf'
  | 'compress-pdf'
  | 'rotate-pdf'
  | 'protect-pdf'
  | 'images-to-pdf';

export interface ConversionOptions {
  quality?: number;
  width?: number;
  height?: number;
  pageRange?: string;
  angle?: 90 | 180 | 270;
  preset?: 'screen' | 'ebook' | 'printer';
  pdfAction?: 'protect' | 'unlock';
  password?: string;
}

export interface ConverterState {
  status: ConversionStateName;
  files: File[];
  detectedFiles: DetectedFile[];
  mixedGroups: FileFormatGroup[] | null;
  sourceFormat: string;
  isSourceLocked: boolean;
  targetFormat: string;
  options: ConversionOptions;
  uploadPercent: number;
  uploadLoadedBytes: number;
  uploadTotalBytes: number;
  jobId: string | null;
  jobResult: JobResponse | null;
  error: AppError | null;
  validationMessage: string | null;
  closestFormats: string[];
  busyRetrySeconds: number | null;
  isBestEffort: boolean;
  warnings: string[];
  startedAtMs: number | null;
}

export const initialConverterState: ConverterState = {
  status: 'idle',
  files: [],
  detectedFiles: [],
  mixedGroups: null,
  sourceFormat: '',
  isSourceLocked: false,
  targetFormat: '',
  options: {},
  uploadPercent: 0,
  uploadLoadedBytes: 0,
  uploadTotalBytes: 0,
  jobId: null,
  jobResult: null,
  error: null,
  validationMessage: null,
  closestFormats: [],
  busyRetrySeconds: null,
  isBestEffort: false,
  warnings: [],
  startedAtMs: null,
};

export type ConverterAction =
  | {
      type: 'FILES_SELECTED';
      files: File[];
      detectedFiles?: DetectedFile[];
      mixedGroups?: FileFormatGroup[] | null;
      sourceFormat?: string;
      defaultTarget?: string;
      validationMessage?: string | null;
      closestFormats?: string[];
    }
  | { type: 'OVERRIDE_DETECTED_FORMAT'; index: number; format: string; defaultTarget?: string }
  | { type: 'SET_SOURCE_FORMAT'; sourceFormat: string; defaultTarget?: string }
  | { type: 'UNLOCK_SOURCE' }
  | { type: 'SWAP_FORMATS' }
  | { type: 'REORDER_FILES'; fromIndex: number; toIndex: number }
  | { type: 'REMOVE_FILE'; index: number }
  | { type: 'SET_TARGET_FORMAT'; targetFormat: string }
  | { type: 'SET_OPTIONS'; options: Partial<ConversionOptions> }
  | { type: 'START_VALIDATION' }
  | { type: 'VALIDATION_FAILED'; message: string }
  | { type: 'WAKING_SERVER' }
  | { type: 'UPLOAD_STARTED'; totalBytes: number; isBestEffort: boolean }
  | { type: 'UPLOAD_PROGRESS'; loaded: number; total: number; percent: number }
  | { type: 'CREATING_JOB' }
  | { type: 'JOB_CREATED'; jobId: string }
  | { type: 'JOB_UPDATED'; job: JobResponse }
  | { type: 'RATE_LIMITED'; retryAfterSeconds: number; error: AppError }
  | { type: 'TICK_BUSY_RETRY' }
  | { type: 'CONVERSION_FAILED'; error: AppError }
  | { type: 'CANCEL' }
  | { type: 'RESTORE_JOB'; jobId: string }
  | { type: 'RESET' };

export function converterReducer(
  state: ConverterState,
  action: ConverterAction,
): ConverterState {
  switch (action.type) {
    case 'FILES_SELECTED': {
      if (action.files.length === 0) {
        return initialConverterState;
      }
      return {
        ...initialConverterState,
        status: 'selected',
        files: action.files,
        detectedFiles: action.detectedFiles ?? [],
        mixedGroups: action.mixedGroups ?? null,
        sourceFormat: action.sourceFormat ?? state.sourceFormat,
        isSourceLocked: Boolean(action.sourceFormat),
        targetFormat: action.defaultTarget ?? state.targetFormat,
        validationMessage: action.validationMessage ?? null,
        closestFormats: action.closestFormats ?? [],
      };
    }

    case 'SET_SOURCE_FORMAT':
      return {
        ...state,
        sourceFormat: action.sourceFormat,
        targetFormat: action.defaultTarget ?? state.targetFormat,
        validationMessage: null,
        closestFormats: [],
        error: null,
      };

    case 'UNLOCK_SOURCE':
      return {
        ...state,
        isSourceLocked: false,
      };

    case 'SWAP_FORMATS': {
      if (!state.sourceFormat || !state.targetFormat) return state;
      return {
        ...state,
        sourceFormat: state.targetFormat,
        targetFormat: state.sourceFormat,
        validationMessage: null,
        error: null,
      };
    }

    case 'OVERRIDE_DETECTED_FORMAT': {
      const updated = state.detectedFiles.map((item, idx) =>
        idx === action.index
          ? { ...item, effectiveFormat: action.format, mismatch: null }
          : item,
      );
      return {
        ...state,
        detectedFiles: updated,
        sourceFormat: action.format,
        targetFormat: action.defaultTarget ?? state.targetFormat,
        validationMessage: null,
        closestFormats: [],
      };
    }

    case 'REORDER_FILES': {
      const { fromIndex, toIndex } = action;
      if (
        fromIndex < 0 ||
        toIndex < 0 ||
        fromIndex >= state.files.length ||
        toIndex >= state.files.length ||
        fromIndex === toIndex
      ) {
        return state;
      }
      const nextFiles = [...state.files];
      const [moved] = nextFiles.splice(fromIndex, 1);
      if (moved) {
        nextFiles.splice(toIndex, 0, moved);
      }
      const nextDetected = [...state.detectedFiles];
      if (nextDetected.length === state.files.length) {
        const [movedDet] = nextDetected.splice(fromIndex, 1);
        if (movedDet) {
          nextDetected.splice(toIndex, 0, movedDet);
        }
      }
      return {
        ...state,
        files: nextFiles,
        detectedFiles: nextDetected,
        validationMessage: null,
      };
    }

    case 'REMOVE_FILE': {
      const nextFiles = state.files.filter((_, i) => i !== action.index);
      if (nextFiles.length === 0) {
        return initialConverterState;
      }
      const nextDetected = state.detectedFiles.filter((_, i) => i !== action.index);
      return {
        ...state,
        files: nextFiles,
        detectedFiles: nextDetected,
        mixedGroups: null,
        validationMessage: null,
      };
    }

    case 'SET_TARGET_FORMAT':
      return {
        ...state,
        targetFormat: action.targetFormat,
        validationMessage: null,
        error: null,
      };

    case 'SET_OPTIONS':
      return {
        ...state,
        options: { ...state.options, ...action.options },
      };

    case 'START_VALIDATION':
      return {
        ...state,
        status: 'validating',
        validationMessage: null,
        error: null,
        busyRetrySeconds: null,
      };

    case 'VALIDATION_FAILED':
      return {
        ...state,
        status: state.files.length > 0 ? 'selected' : 'idle',
        validationMessage: action.message,
      };

    case 'WAKING_SERVER':
      return {
        ...state,
        status: 'waking_server',
        startedAtMs: state.startedAtMs ?? Date.now(),
      };

    case 'UPLOAD_STARTED':
      return {
        ...state,
        status: 'uploading',
        uploadPercent: 0,
        uploadLoadedBytes: 0,
        uploadTotalBytes: action.totalBytes,
        isBestEffort: action.isBestEffort,
        busyRetrySeconds: null,
        error: null,
        startedAtMs: state.startedAtMs ?? Date.now(),
      };

    case 'UPLOAD_PROGRESS':
      return {
        ...state,
        uploadLoadedBytes: action.loaded,
        uploadTotalBytes: action.total,
        uploadPercent: action.percent,
      };

    case 'CREATING_JOB':
      return {
        ...state,
        status: 'creating_job',
        uploadPercent: 100,
        busyRetrySeconds: null,
        error: null,
      };

    case 'JOB_CREATED':
      return {
        ...state,
        status: 'queued',
        jobId: action.jobId,
        busyRetrySeconds: null,
        error: null,
        startedAtMs: state.startedAtMs ?? Date.now(),
      };

    case 'JOB_UPDATED': {
      const { job } = action;
      const mergedWarnings =
        job.warnings && job.warnings.length > 0 ? job.warnings : state.warnings;

      if (job.status === 'done') {
        return {
          ...state,
          status: 'done',
          jobResult: job,
          warnings: mergedWarnings,
          error: null,
        };
      }

      if (job.status === 'failed') {
        return {
          ...state,
          status: 'failed',
          jobResult: job,
          warnings: mergedWarnings,
        };
      }

      if (job.status === 'expired') {
        return {
          ...state,
          status: 'expired',
          jobResult: job,
        };
      }

      return {
        ...state,
        status: job.status === 'processing' ? 'processing' : 'queued',
        jobResult: job,
        warnings: mergedWarnings,
      };
    }

    case 'RATE_LIMITED':
      return {
        ...state,
        busyRetrySeconds: action.retryAfterSeconds,
        error: action.error,
      };

    case 'TICK_BUSY_RETRY':
      if (state.busyRetrySeconds === null || state.busyRetrySeconds <= 0) {
        return state;
      }
      return {
        ...state,
        busyRetrySeconds: state.busyRetrySeconds - 1,
      };

    case 'CONVERSION_FAILED':
      return {
        ...state,
        status: 'failed',
        error: action.error,
        busyRetrySeconds: null,
      };

    case 'CANCEL':
      return {
        ...state,
        status: 'cancelled',
        busyRetrySeconds: null,
      };

    case 'RESTORE_JOB':
      return {
        ...initialConverterState,
        status: 'queued',
        jobId: action.jobId,
        startedAtMs: Date.now(),
      };

    case 'RESET':
      return initialConverterState;

    default:
      return state;
  }
}
