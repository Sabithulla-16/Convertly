-- Phase 2: Jobs table, RLS, and private Storage buckets
-- Run in Supabase SQL Editor or via Supabase CLI migrations.

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

CREATE TABLE IF NOT EXISTS public.jobs (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    status text NOT NULL DEFAULT 'queued'
        CHECK (status IN ('queued', 'processing', 'done', 'failed', 'expired')),
    input_path text NOT NULL,
    output_path text,
    source_format text NOT NULL,
    target_format text NOT NULL,
    original_filename text NOT NULL,
    size_bytes bigint NOT NULL CHECK (size_bytes > 0),
    error_message text,
    created_at timestamptz NOT NULL DEFAULT now(),
    started_at timestamptz,
    finished_at timestamptz,
    expires_at timestamptz NOT NULL,
    client_ip_hash text NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_jobs_status_created_at
    ON public.jobs (status, created_at);

CREATE INDEX IF NOT EXISTS idx_jobs_expires_at
    ON public.jobs (expires_at);

-- Row Level Security (RLS)
-- Enable RLS with NO anon/authenticated policies.
-- Only the backend using the Supabase service_role key (which bypasses RLS)
-- can read, insert, or update rows in public.jobs.
ALTER TABLE public.jobs ENABLE ROW LEVEL SECURITY;

-- Private Storage buckets for direct browser upload/download via signed URLs.
INSERT INTO storage.buckets (id, name, public)
VALUES
    ('uploads', 'uploads', false),
    ('results', 'results', false)
ON CONFLICT (id) DO NOTHING;
