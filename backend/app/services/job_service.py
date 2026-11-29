"""Database operations for conversion jobs in Supabase Postgres."""

import asyncio
from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID

from app.core.resilience import retry_async
from app.core.secrets import strip_secrets
from app.schemas.jobs import JobStatus
from supabase import Client


class JobNotFoundError(LookupError):
    """Raised when a job ID does not exist."""


class JobService:
    """CRUD service for the public.jobs table with idempotent state transitions."""

    def __init__(
        self,
        client: Client,
        timeout_seconds: float = 15.0,
        retry_attempts: int = 3,
    ) -> None:
        self._client = client
        self._timeout_seconds = timeout_seconds
        self._retry_attempts = retry_attempts

    async def _run_db(self, fn: Any, name: str) -> Any:
        return await retry_async(
            lambda: asyncio.wait_for(asyncio.to_thread(fn), timeout=self._timeout_seconds),
            attempts=self._retry_attempts,
            operation_name=name,
        )

    async def create_job(
        self,
        *,
        input_path: str,
        input_paths: list[str] | None = None,
        options: dict[str, Any] | None = None,
        source_format: str,
        target_format: str,
        original_filename: str,
        size_bytes: int,
        client_ip_hash: str,
        ttl_hours: int,
        max_attempts: int = 3,
    ) -> dict[str, Any]:
        """Insert a new queued job row with a 24h (configurable) expiration."""
        now = datetime.now(timezone.utc)
        resolved_paths = list(input_paths) if input_paths else [input_path]
        safe_options = strip_secrets(options)
        payload: dict[str, Any] = {
            "status": JobStatus.QUEUED.value,
            "input_path": resolved_paths[0],
            "input_paths": resolved_paths,
            "options": safe_options,
            "source_format": source_format,
            "target_format": target_format,
            "original_filename": original_filename,
            "size_bytes": size_bytes,
            "original_size_bytes": size_bytes,
            "expires_at": (now + timedelta(hours=ttl_hours)).isoformat(),
            "client_ip_hash": client_ip_hash,
            "attempts": 0,
            "max_attempts": max_attempts,
        }
        response = await asyncio.to_thread(
            lambda: self._client.table("jobs").insert(payload).execute()
        )
        rows = response.data or []
        if not rows:
            raise RuntimeError("Supabase did not return the created job row.")
        return rows[0]

    async def get_job(self, job_id: UUID) -> dict[str, Any]:
        """Fetch a single job row by UUID."""
        response = await asyncio.to_thread(
            lambda: self._client.table("jobs")
            .select("*")
            .eq("id", str(job_id))
            .limit(1)
            .execute()
        )
        rows = response.data or []
        if not rows:
            raise JobNotFoundError(f"Job {job_id} was not found.")
        return rows[0]

    async def mark_processing(self, job_id: UUID) -> None:
        """Idempotently transition a job from queued/processing to processing."""
        now = datetime.now(timezone.utc).isoformat()
        await self._run_db(
            lambda: self._client.table("jobs")
            .update({"status": JobStatus.PROCESSING.value, "started_at": now})
            .eq("id", str(job_id))
            .in_("status", [JobStatus.QUEUED.value, JobStatus.PROCESSING.value])
            .execute(),
            "jobs.mark_processing",
        )

    async def mark_done(
        self,
        job_id: UUID,
        output_path: str,
        *,
        outputs: list[dict[str, Any]] | None = None,
        warnings: list[dict[str, str]] | None = None,
        original_size_bytes: int | None = None,
        output_size_bytes: int | None = None,
        output_filename: str | None = None,
    ) -> None:
        """Idempotently transition a job to done (no-op if already done/expired)."""
        now = datetime.now(timezone.utc).isoformat()
        update_payload: dict[str, Any] = {
            "status": JobStatus.DONE.value,
            "output_path": output_path,
            "finished_at": now,
            "error_message": None,
            "error_code": None,
        }
        if outputs is not None:
            update_payload["outputs"] = outputs
        if warnings is not None:
            update_payload["warnings"] = warnings
        if original_size_bytes is not None:
            update_payload["original_size_bytes"] = original_size_bytes
        if output_size_bytes is not None:
            update_payload["output_size_bytes"] = output_size_bytes
        if output_filename is not None:
            update_payload["output_filename"] = output_filename

        await self._run_db(
            lambda: self._client.table("jobs")
            .update(update_payload)
            .eq("id", str(job_id))
            .not_.in_("status", [JobStatus.DONE.value, JobStatus.EXPIRED.value])
            .execute(),
            "jobs.mark_done",
        )

    async def mark_failed(
        self,
        job_id: UUID,
        error_message: str,
        *,
        error_code: str | None = None,
    ) -> None:
        """Idempotently transition a job to failed (never overwrites done/expired)."""
        now = datetime.now(timezone.utc).isoformat()
        payload: dict[str, Any] = {
            "status": JobStatus.FAILED.value,
            "finished_at": now,
            "error_message": error_message[:1000],
        }
        if error_code:
            payload["error_code"] = error_code
        await self._run_db(
            lambda: self._client.table("jobs")
            .update(payload)
            .eq("id", str(job_id))
            .not_.in_("status", [JobStatus.DONE.value, JobStatus.EXPIRED.value])
            .execute(),
            "jobs.mark_failed",
        )

    async def count_queued_jobs(self) -> int:
        """Count currently queued/processing jobs for admission control."""
        response = await asyncio.to_thread(
            lambda: self._client.table("jobs")
            .select("id", count="exact")
            .in_("status", [JobStatus.QUEUED.value, JobStatus.PROCESSING.value])
            .limit(1)
            .execute()
        )
        if getattr(response, "count", None) is not None:
            return int(response.count)
        return len(response.data or [])

    async def claim_next_job(self) -> dict[str, Any] | None:
        """Atomically claim the oldest queued job via FOR UPDATE SKIP LOCKED RPC."""
        response = await asyncio.to_thread(
            lambda: self._client.rpc("claim_next_job", {}).execute()
        )
        rows = response.data or []
        return rows[0] if rows else None

    async def requeue_job(self, job_id: UUID, reason: str) -> None:
        """Return an in-flight job to queued status (e.g., on SIGTERM shutdown)."""
        await asyncio.to_thread(
            lambda: self._client.table("jobs")
            .update(
                {
                    "status": JobStatus.QUEUED.value,
                    "started_at": None,
                    "error_message": reason[:1000],
                }
            )
            .eq("id", str(job_id))
            .execute()
        )

    async def recover_stuck_jobs(self) -> int:
        """Requeue any stuck 'processing' jobs left behind by a previous crash."""
        response = await asyncio.to_thread(
            lambda: self._client.rpc("requeue_stuck_jobs", {}).execute()
        )
        data = response.data
        if isinstance(data, int):
            return data
        return 0
