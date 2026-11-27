import { http, HttpResponse } from 'msw';
import { describe, expect, it } from 'vitest';
import { apiClient } from '@/lib/api/client';
import { AppError } from '@/lib/api/errors';
import { server } from '@/tests/mocks/server';

const API_URL = 'http://localhost:8000';

describe('apiClient', () => {
  it('parses /health response', async () => {
    const data = await apiClient.getHealth();
    expect(data.status).toBe('ok');
  });

  it('parses /formats response', async () => {
    const formats = await apiClient.getFormats();
    expect(formats).toHaveLength(3);
    expect(formats[0]).toMatchObject({ source: 'docx', target: 'pdf', best_effort: false });
  });

  it('normalizes 413 JSON error payload into AppError', async () => {
    server.use(
      http.post(`${API_URL}/uploads/sign`, () =>
        HttpResponse.json(
          { code: 'FILE_TOO_LARGE', message: 'PPTX files must be under 15 MB.' },
          { status: 413 },
        ),
      ),
    );

    await expect(
      apiClient.signUpload({ filename: 'deck.pptx', size_bytes: 20_000_000 }),
    ).rejects.toMatchObject({
      name: 'AppError',
      code: 'FILE_TOO_LARGE',
      message: 'PPTX files must be under 15 MB.',
      retryable: false,
      status: 413,
    });
  });

  it('extracts Retry-After on 503 responses', async () => {
    server.use(
      http.post(`${API_URL}/jobs`, () =>
        HttpResponse.json(
          { code: 'SERVER_BUSY', message: 'Worker pool is saturated.' },
          { status: 503, headers: { 'Retry-After': '12' } },
        ),
      ),
    );

    try {
      await apiClient.createJob({
        input_path: 'uploads/a.docx',
        original_filename: 'a.docx',
        size_bytes: 1024,
        target_format: 'pdf',
      });
      expect.unreachable('Expected createJob to throw');
    } catch (error) {
      expect(error).toBeInstanceOf(AppError);
      const appError = error as AppError;
      expect(appError.retryable).toBe(true);
      expect(appError.retryAfter).toBe(12);
      expect(appError.status).toBe(503);
    }
  });

  it('throws INVALID_RESPONSE when Zod validation fails', async () => {
    server.use(
      http.get(`${API_URL}/health`, () => HttpResponse.json({ unexpected: 123 })),
    );

    await expect(apiClient.getHealth()).rejects.toMatchObject({
      code: 'INVALID_RESPONSE',
      retryable: false,
    });
  });

  it('aborts and normalizes timeout via AbortController', async () => {
    server.use(
      http.get(`${API_URL}/health`, async () => {
        await new Promise((resolve) => setTimeout(resolve, 200));
        return HttpResponse.json({ status: 'ok' });
      }),
    );

    await expect(apiClient.getHealth({ timeoutMs: 25 })).rejects.toMatchObject({
      code: 'TIMEOUT',
      retryable: true,
    });
  });
});
