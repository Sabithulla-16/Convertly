-- Step 4: Persistent Postgres-backed queue using FOR UPDATE SKIP LOCKED

ALTER TABLE public.jobs
    ADD COLUMN IF NOT EXISTS attempts integer NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS max_attempts integer NOT NULL DEFAULT 3;

-- Atomically claim the oldest queued job for processing.
CREATE OR REPLACE FUNCTION public.claim_next_job()
RETURNS SETOF public.jobs
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    claimed_id uuid;
BEGIN
    SELECT id INTO claimed_id
    FROM public.jobs
    WHERE status = 'queued'
    ORDER BY created_at ASC
    FOR UPDATE SKIP LOCKED
    LIMIT 1;

    IF claimed_id IS NULL THEN
        RETURN;
    END IF;

    RETURN QUERY
    UPDATE public.jobs
    SET status = 'processing',
        started_at = now(),
        attempts = attempts + 1
    WHERE id = claimed_id
    RETURNING *;
END;
$$;

-- Startup recovery: requeue stuck 'processing' jobs left behind by a crash/restart,
-- or mark them 'failed' once attempts >= max_attempts.
CREATE OR REPLACE FUNCTION public.requeue_stuck_jobs()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    requeued_count integer := 0;
BEGIN
    UPDATE public.jobs
    SET status = 'failed',
        finished_at = now(),
        error_message = 'Job exceeded maximum attempts after worker interruption.'
    WHERE status = 'processing'
      AND attempts >= max_attempts;

    UPDATE public.jobs
    SET status = 'queued',
        started_at = NULL,
        error_message = 'Requeued after worker restart.'
    WHERE status = 'processing'
      AND attempts < max_attempts;

    GET DIAGNOSTICS requeued_count = ROW_COUNT;
    RETURN requeued_count;
END;
$$;
