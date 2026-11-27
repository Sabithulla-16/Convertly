import { apiErrorPayloadSchema } from '@/lib/validation/api-schemas';

export type ErrorCode =
  | 'VALIDATION_ERROR'
  | 'FILE_TOO_LARGE'
  | 'UNSUPPORTED_FORMAT'
  | 'SERVER_BUSY'
  | 'SERVER_ERROR'
  | 'NETWORK_ERROR'
  | 'TIMEOUT'
  | 'ABORTED'
  | 'INVALID_RESPONSE'
  | string;

export interface AppErrorInit {
  code: ErrorCode;
  message: string;
  retryable: boolean;
  retryAfter?: number;
  status?: number;
  requestId?: string;
  cause?: unknown;
}

export class AppError extends Error {
  readonly code: ErrorCode;
  readonly retryable: boolean;
  readonly retryAfter?: number;
  readonly status?: number;
  readonly requestId?: string;

  constructor(init: AppErrorInit) {
    super(init.message);
    this.name = 'AppError';
    this.code = init.code;
    this.retryable = init.retryable;
    this.retryAfter = init.retryAfter;
    this.status = init.status;
    this.requestId = init.requestId;
    if (init.cause !== undefined) {
      this.cause = init.cause;
    }
  }
}

export function isAppError(error: unknown): error is AppError {
  return error instanceof AppError;
}

/**
 * Parses an HTTP Retry-After header (integer seconds or HTTP date) into seconds.
 */
export function parseRetryAfter(headerValue: string | null): number | undefined {
  if (!headerValue) return undefined;
  const trimmed = headerValue.trim();
  const seconds = Number(trimmed);
  if (Number.isFinite(seconds) && seconds >= 0) {
    return Math.ceil(seconds);
  }
  const targetDateMs = Date.parse(trimmed);
  if (!Number.isNaN(targetDateMs)) {
    const diffSeconds = Math.ceil((targetDateMs - Date.now()) / 1000);
    return diffSeconds > 0 ? diffSeconds : 1;
  }
  return undefined;
}

const FRIENDLY_STATUS_MESSAGES: Record<number, { code: ErrorCode; message: string; retryable: boolean }> = {
  400: {
    code: 'VALIDATION_ERROR',
    message: 'The request could not be processed. Check your file and options.',
    retryable: false,
  },
  413: {
    code: 'FILE_TOO_LARGE',
    message: 'This file exceeds the maximum allowed size.',
    retryable: false,
  },
  415: {
    code: 'UNSUPPORTED_FORMAT',
    message: 'This file format or conversion pair is not supported.',
    retryable: false,
  },
  422: {
    code: 'VALIDATION_ERROR',
    message: 'Some conversion options or file details are invalid.',
    retryable: false,
  },
  429: {
    code: 'SERVER_BUSY',
    message: 'The server is busy right now. Please wait a moment and try again.',
    retryable: true,
  },
  503: {
    code: 'SERVER_BUSY',
    message: 'The conversion service is temporarily unavailable. Please try again shortly.',
    retryable: true,
  },
};

/**
 * Normalizes an HTTP Response + optional JSON body into an AppError.
 */
export function normalizeHttpError(
  response: Response,
  rawBody: unknown,
): AppError {
  const status = response.status;
  const requestId = response.headers.get('x-request-id') ?? undefined;
  const retryAfter =
    status === 429 || status === 503
      ? parseRetryAfter(response.headers.get('retry-after')) ?? 5
      : undefined;

  const parsedPayload = apiErrorPayloadSchema.safeParse(rawBody);
  const mapped = FRIENDLY_STATUS_MESSAGES[status];

  if (parsedPayload.success) {
    const retryable = status === 429 || status === 503 || status >= 500;
    return new AppError({
      code: parsedPayload.data.code,
      message: parsedPayload.data.message,
      retryable,
      retryAfter,
      status,
      requestId,
    });
  }

  if (mapped) {
    return new AppError({
      code: mapped.code,
      message: mapped.message,
      retryable: mapped.retryable,
      retryAfter,
      status,
      requestId,
    });
  }

  return new AppError({
    code: 'SERVER_ERROR',
    message: 'Something went wrong on the server. Please try again.',
    retryable: status >= 500,
    retryAfter,
    status,
    requestId,
  });
}

/**
 * Normalizes any thrown error (network failure, AbortError, ZodError, AppError) into an AppError.
 */
export function normalizeUnknownError(error: unknown, timedOut = false): AppError {
  if (isAppError(error)) {
    return error;
  }

  if (timedOut) {
    return new AppError({
      code: 'TIMEOUT',
      message: 'The request timed out. The server may be waking up or busy.',
      retryable: true,
      cause: error,
    });
  }

  if (error instanceof DOMException && error.name === 'AbortError') {
    return new AppError({
      code: 'ABORTED',
      message: 'The request was cancelled.',
      retryable: false,
      cause: error,
    });
  }

  if (error instanceof TypeError) {
    return new AppError({
      code: 'NETWORK_ERROR',
      message: 'Unable to reach the server. Check your connection and try again.',
      retryable: true,
      cause: error,
    });
  }

  return new AppError({
    code: 'SERVER_ERROR',
    message: 'An unexpected error occurred. Please try again.',
    retryable: true,
    cause: error,
  });
}
