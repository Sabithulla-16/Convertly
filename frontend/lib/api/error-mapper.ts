import type { AppError } from '@/lib/api/errors';

export type ErrorCategory =
  | 'validation'
  | 'network'
  | 'server_busy'
  | 'job_failed'
  | 'expired'
  | 'cancelled'
  | 'unknown';

export interface MappedErrorUI {
  category: ErrorCategory;
  title: string;
  description: string;
  actionLabel: string;
  canRetrySameFile: boolean;
  requestId?: string;
}

export interface MapErrorInput {
  status: string;
  error: AppError | null;
  jobErrorMessage?: string | null;
  jobId?: string | null;
}

/**
 * Maps any conversion or API error into a friendly, actionable UI structure.
 */
export function mapErrorToUI({
  status,
  error,
  jobErrorMessage,
  jobId,
}: MapErrorInput): MappedErrorUI {
  if (status === 'expired') {
    return {
      category: 'expired',
      title: 'File expired',
      description:
        'Uploaded and converted files are automatically deleted after 24 hours. Upload the file again to run a new conversion.',
      actionLabel: 'Convert another',
      canRetrySameFile: false,
    };
  }

  if (status === 'cancelled') {
    return {
      category: 'cancelled',
      title: 'Conversion cancelled',
      description: 'You cancelled this conversion. Your file was not processed.',
      actionLabel: 'Start over',
      canRetrySameFile: false,
    };
  }

  if (error) {
    if (error.code === 'SERVER_BUSY' || error.status === 429 || error.status === 503) {
      return {
        category: 'server_busy',
        title: 'Server is busy',
        description:
          error.message || 'The conversion queue is full right now. Please try again in a few seconds.',
        actionLabel: 'Try again',
        canRetrySameFile: true,
        requestId: error.requestId,
      };
    }

    if (error.code === 'NETWORK_ERROR' || error.code === 'TIMEOUT') {
      return {
        category: 'network',
        title: 'Connection interrupted',
        description:
          'We could not reach the server. Check your internet connection and try again.',
        actionLabel: 'Retry',
        canRetrySameFile: true,
        requestId: error.requestId,
      };
    }

    if (
      error.code === 'VALIDATION_ERROR' ||
      error.code === 'FILE_TOO_LARGE' ||
      error.code === 'UNSUPPORTED_FORMAT' ||
      error.status === 400 ||
      error.status === 413 ||
      error.status === 415 ||
      error.status === 422
    ) {
      return {
        category: 'validation',
        title: 'File or option cannot be processed',
        description: error.message,
        actionLabel: 'Choose another file',
        canRetrySameFile: false,
        requestId: error.requestId,
      };
    }

    if (error.status && error.status >= 500) {
      return {
        category: 'unknown',
        title: 'Unexpected server error',
        description:
          'Something went wrong on our side while handling this request. Please try again.',
        actionLabel: 'Try again',
        canRetrySameFile: true,
        requestId: error.requestId ?? jobId ?? undefined,
      };
    }
  }

  if (jobErrorMessage) {
    return {
      category: 'job_failed',
      title: 'Conversion failed',
      description: jobErrorMessage,
      actionLabel: 'Try again',
      canRetrySameFile: true,
      requestId: error?.requestId ?? jobId ?? undefined,
    };
  }

  return {
    category: 'unknown',
    title: 'Conversion failed',
    description:
      error?.message || 'An unexpected error occurred during conversion. Please try again.',
    actionLabel: 'Try again',
    canRetrySameFile: true,
    requestId: error?.requestId ?? jobId ?? undefined,
  };
}
