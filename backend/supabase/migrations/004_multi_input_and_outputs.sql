-- Step 2/4/6: Multi-input paths, persisted non-secret options, multi-outputs, and result metadata.
ALTER TABLE public.jobs
    ADD COLUMN IF NOT EXISTS input_paths jsonb NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS options jsonb NOT NULL DEFAULT '{}'::jsonb,
    ADD COLUMN IF NOT EXISTS outputs jsonb NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS warnings jsonb NOT NULL DEFAULT '[]'::jsonb,
    ADD COLUMN IF NOT EXISTS original_size_bytes bigint,
    ADD COLUMN IF NOT EXISTS output_size_bytes bigint,
    ADD COLUMN IF NOT EXISTS output_filename text,
    ADD COLUMN IF NOT EXISTS error_code text;
