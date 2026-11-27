import { z } from 'zod';
import { env } from '@/lib/env';
import { AppError, normalizeHttpError, normalizeUnknownError } from '@/lib/api/errors';
import {
  createJobRequestSchema,
  createJobResponseSchema,
  formatsResponseSchema,
  healthResponseSchema,
  jobResponseSchema,
  signUploadRequestSchema,
  signUploadResponseSchema,
  type CreateJobRequest,
  type CreateJobResponse,
  type FormatPair,
  type HealthResponse,
  type JobResponse,
  type SignUploadRequest,
  type SignUploadResponse,
} from '@/lib/validation/api-schemas';

export interface RequestOptions {
  signal?: AbortSignal;
  timeoutMs?: number;
}

async function requestJson<T>(
  path: string,
  schema: z.ZodType<T, z.ZodTypeDef, unknown>,
  init: RequestInit & RequestOptions = {},
): Promise<T> {
  const { signal: externalSignal, timeoutMs = env.apiTimeoutMs, ...fetchInit } = init;

  const controller = new AbortController();
  let timedOut = false;

  const timeoutId = setTimeout(() => {
    timedOut = true;
    controller.abort();
  }, timeoutMs);

  const onExternalAbort = () => {
    controller.abort();
  };

  if (externalSignal) {
    if (externalSignal.aborted) {
      clearTimeout(timeoutId);
      throw new AppError({
        code: 'ABORTED',
        message: 'The request was cancelled.',
        retryable: false,
      });
    }
    externalSignal.addEventListener('abort', onExternalAbort, { once: true });
  }

  try {
    const response = await fetch(`${env.apiUrl}${path}`, {
      ...fetchInit,
      signal: controller.signal,
      headers: {
        Accept: 'application/json',
        ...(fetchInit.body ? { 'Content-Type': 'application/json' } : {}),
        ...fetchInit.headers,
      },
    });

    const text = await response.text();
    let parsedBody: unknown = null;
    if (text.length > 0) {
      try {
        parsedBody = JSON.parse(text);
      } catch {
        parsedBody = null;
      }
    }

    if (!response.ok) {
      throw normalizeHttpError(response, parsedBody);
    }

    const validated = schema.safeParse(parsedBody);
    if (!validated.success) {
      throw new AppError({
        code: 'INVALID_RESPONSE',
        message: 'Received an unexpected response from the server.',
        retryable: false,
        status: response.status,
        cause: validated.error,
      });
    }

    return validated.data;
  } catch (error) {
    throw normalizeUnknownError(error, timedOut);
  } finally {
    clearTimeout(timeoutId);
    if (externalSignal) {
      externalSignal.removeEventListener('abort', onExternalAbort);
    }
  }
}

export const apiClient = {
  getHealth(options?: RequestOptions): Promise<HealthResponse> {
    return requestJson('/health', healthResponseSchema, {
      method: 'GET',
      ...options,
    });
  },

  getFormats(options?: RequestOptions): Promise<FormatPair[]> {
    return requestJson('/formats', formatsResponseSchema, {
      method: 'GET',
      ...options,
    });
  },

  signUpload(body: SignUploadRequest, options?: RequestOptions): Promise<SignUploadResponse> {
    const payload = signUploadRequestSchema.parse(body);
    return requestJson('/uploads/sign', signUploadResponseSchema, {
      method: 'POST',
      body: JSON.stringify(payload),
      ...options,
    });
  },

  createJob(body: CreateJobRequest, options?: RequestOptions): Promise<CreateJobResponse> {
    const payload = createJobRequestSchema.parse(body);
    return requestJson('/jobs', createJobResponseSchema, {
      method: 'POST',
      body: JSON.stringify(payload),
      ...options,
    });
  },

  getJob(jobId: string, options?: RequestOptions): Promise<JobResponse> {
    return requestJson(`/jobs/${encodeURIComponent(jobId)}`, jobResponseSchema, {
      method: 'GET',
      ...options,
    });
  },
};
