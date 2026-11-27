import { z } from 'zod';

export const healthResponseSchema = z
  .object({
    status: z.string(),
  })
  .passthrough();

export type HealthResponse = z.infer<typeof healthResponseSchema>;

export const formatPairSchema = z
  .object({
    source: z.string().min(1),
    target: z.string().min(1),
    best_effort: z.boolean().optional().default(false),
    max_size_mb: z.number().positive().optional(),
    max_size_bytes: z.number().positive().optional(),
    notes: z.string().optional(),
  })
  .passthrough();

export type FormatPair = z.infer<typeof formatPairSchema>;

export const formatsResponseSchema = z.union([
  z.array(formatPairSchema),
  z
    .object({
      pairs: z.array(formatPairSchema),
    })
    .passthrough()
    .transform((data) => data.pairs),
  z
    .object({
      formats: z.array(formatPairSchema),
    })
    .passthrough()
    .transform((data) => data.formats),
]);

export const signUploadRequestSchema = z.object({
  filename: z.string().min(1),
  size_bytes: z.number().int().positive(),
});

export type SignUploadRequest = z.infer<typeof signUploadRequestSchema>;

export const signUploadResponseSchema = z
  .object({
    upload_url: z.string().url(),
    object_path: z.string().min(1),
  })
  .passthrough();

export type SignUploadResponse = z.infer<typeof signUploadResponseSchema>;

export const createJobRequestSchema = z.object({
  input_path: z.string().min(1),
  original_filename: z.string().min(1),
  size_bytes: z.number().int().positive(),
  target_format: z.string().min(1),
  options: z.record(z.unknown()).optional(),
});

export type CreateJobRequest = z.infer<typeof createJobRequestSchema>;

export const createJobResponseSchema = z
  .object({
    id: z.string().min(1),
    status: z.enum(['queued', 'processing', 'done', 'failed', 'expired']).optional(),
  })
  .passthrough();

export type CreateJobResponse = z.infer<typeof createJobResponseSchema>;

export const jobStatusEnum = z.enum(['queued', 'processing', 'done', 'failed', 'expired']);
export type JobStatus = z.infer<typeof jobStatusEnum>;

export const jobResponseSchema = z
  .object({
    id: z.string().min(1),
    status: jobStatusEnum,
    error_message: z.string().nullable().optional(),
    warnings: z.array(z.string()).optional().default([]),
    download_url: z.string().url().nullable().optional(),
    expires_at: z.string().nullable().optional(),
    output_filename: z.string().nullable().optional(),
    output_size: z.number().nonnegative().nullable().optional(),
    size_bytes: z.number().nonnegative().nullable().optional(),
  })
  .passthrough();

export type JobResponse = z.infer<typeof jobResponseSchema>;

export const apiErrorPayloadSchema = z.object({
  code: z.string().min(1),
  message: z.string().min(1),
});

export type ApiErrorPayload = z.infer<typeof apiErrorPayloadSchema>;
