import { describe, expect, it } from 'vitest';
import { AppError } from '@/lib/api/errors';
import {
  converterReducer,
  initialConverterState,
} from '@/features/converter/machine';
import {
  formatExpiryCountdown,
  validateSelectedFiles,
} from '@/features/converter/validation';

describe('converterReducer', () => {
  it('handles full happy-path state transitions', () => {
    const file = new File(['hello'], 'report.docx', {
      type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    });

    let state = converterReducer(initialConverterState, {
      type: 'FILES_SELECTED',
      files: [file],
      defaultTarget: 'pdf',
    });
    expect(state.status).toBe('selected');
    expect(state.targetFormat).toBe('pdf');

    state = converterReducer(state, { type: 'START_VALIDATION' });
    expect(state.status).toBe('validating');

    state = converterReducer(state, {
      type: 'UPLOAD_STARTED',
      totalBytes: 5,
      isBestEffort: false,
    });
    expect(state.status).toBe('uploading');

    state = converterReducer(state, {
      type: 'UPLOAD_PROGRESS',
      loaded: 5,
      total: 5,
      percent: 100,
    });
    expect(state.uploadPercent).toBe(100);

    state = converterReducer(state, { type: 'CREATING_JOB' });
    expect(state.status).toBe('creating_job');

    state = converterReducer(state, { type: 'JOB_CREATED', jobId: 'job_abc' });
    expect(state.status).toBe('queued');
    expect(state.jobId).toBe('job_abc');

    state = converterReducer(state, {
      type: 'JOB_UPDATED',
      job: { id: 'job_abc', status: 'processing', warnings: [] },
    });
    expect(state.status).toBe('processing');

    state = converterReducer(state, {
      type: 'JOB_UPDATED',
      job: {
        id: 'job_abc',
        status: 'done',
        warnings: [],
        download_url: 'https://storage.example.com/report.pdf',
      },
    });
    expect(state.status).toBe('done');
    expect(state.jobResult?.download_url).toBe('https://storage.example.com/report.pdf');
  });

  it('reorders and removes files cleanly', () => {
    const f1 = new File(['1'], 'a.pdf');
    const f2 = new File(['2'], 'b.pdf');
    let state = converterReducer(initialConverterState, {
      type: 'FILES_SELECTED',
      files: [f1, f2],
    });

    state = converterReducer(state, { type: 'REORDER_FILES', fromIndex: 0, toIndex: 1 });
    expect(state.files.map((f) => f.name)).toEqual(['b.pdf', 'a.pdf']);

    state = converterReducer(state, { type: 'REMOVE_FILE', index: 0 });
    expect(state.files.map((f) => f.name)).toEqual(['a.pdf']);

    state = converterReducer(state, { type: 'REMOVE_FILE', index: 0 });
    expect(state.status).toBe('idle');
  });

  it('tracks rate-limit countdown and ticks down', () => {
    const err = new AppError({
      code: 'SERVER_BUSY',
      message: 'Busy',
      retryable: true,
      retryAfter: 5,
      status: 503,
    });

    let state = converterReducer(initialConverterState, {
      type: 'RATE_LIMITED',
      retryAfterSeconds: 5,
      error: err,
    });
    expect(state.busyRetrySeconds).toBe(5);

    state = converterReducer(state, { type: 'TICK_BUSY_RETRY' });
    expect(state.busyRetrySeconds).toBe(4);
  });
});

describe('validateSelectedFiles', () => {
  const formats = [
    { source: 'pptx', target: 'pdf', best_effort: false, max_size_mb: 15 },
    { source: 'png', target: 'jpg', best_effort: false, max_size_mb: 50 },
  ];

  it('returns specific size message for oversized PPTX', () => {
    const big = new File(['x'], 'slides.pptx');
    Object.defineProperty(big, 'size', { value: 16 * 1024 * 1024 });

    const res = validateSelectedFiles({
      files: [big],
      targetFormat: 'pdf',
      formats,
    });

    expect(res).toEqual({
      valid: false,
      message: 'PPTX files must be under 15 MB.',
    });
  });

  it('rejects unsupported target pairs', () => {
    const file = new File(['x'], 'photo.png');
    const res = validateSelectedFiles({
      files: [file],
      targetFormat: 'docx',
      formats,
    });
    expect(res.valid).toBe(false);
    if (!res.valid) {
      expect(res.message).toMatch(/not supported/i);
    }
  });
});

describe('formatExpiryCountdown', () => {
  it('formats hours and minutes remaining', () => {
    const now = Date.UTC(2026, 0, 1, 0, 0, 0);
    const expires = new Date(now + (23 * 60 + 12) * 60_000).toISOString();
    expect(formatExpiryCountdown(expires, now)).toBe('23h 12m');
  });
});
