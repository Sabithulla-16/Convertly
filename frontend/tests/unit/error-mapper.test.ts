import { describe, expect, it } from 'vitest';
import { AppError } from '@/lib/api/errors';
import { mapErrorToUI } from '@/lib/api/error-mapper';

describe('mapErrorToUI', () => {
  it('maps expired status with 24h deletion explanation', () => {
    const res = mapErrorToUI({ status: 'expired', error: null });
    expect(res.category).toBe('expired');
    expect(res.description).toMatch(/24 hours/i);
    expect(res.canRetrySameFile).toBe(false);
  });

  it('maps network error to retryable connection message', () => {
    const res = mapErrorToUI({
      status: 'failed',
      error: new AppError({
        code: 'NETWORK_ERROR',
        message: 'Network down',
        retryable: true,
      }),
    });
    expect(res.category).toBe('network');
    expect(res.canRetrySameFile).toBe(true);
    expect(res.actionLabel).toBe('Retry');
  });

  it('maps unknown 5xx error with requestId reference', () => {
    const res = mapErrorToUI({
      status: 'failed',
      error: new AppError({
        code: 'SERVER_ERROR',
        message: 'Internal error',
        retryable: true,
        status: 500,
        requestId: 'req_987',
      }),
    });
    expect(res.category).toBe('unknown');
    expect(res.requestId).toBe('req_987');
    expect(res.canRetrySameFile).toBe(true);
  });

  it('maps job_failed with backend error_message', () => {
    const res = mapErrorToUI({
      status: 'failed',
      error: null,
      jobErrorMessage: 'Password-protected PDFs cannot be converted.',
      jobId: 'job_456',
    });
    expect(res.category).toBe('job_failed');
    expect(res.description).toBe('Password-protected PDFs cannot be converted.');
    expect(res.requestId).toBe('job_456');
  });
});
