"""Background conversion runner with timeouts, retries, and temp cleanup."""

import asyncio
import logging
import time
import zipfile
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any
from uuid import UUID

from app.converters.base import ConversionError, ConversionResult
from app.converters.registry import ConverterRegistry
from app.core.config import get_settings
from app.core.limits import ZipBombError, validate_zip_safety
from app.core.metrics import metrics
from app.core.operations import ErrorCode, map_exception_to_error_code
from app.core.security import MalwareDetectedError, scan_file_with_clamav
from app.services.job_service import JobService
from app.services.storage_service import StorageError, StorageService
from app.services.supabase_client import SupabaseConfigError
from app.utils.temp_files import job_temp_dir
from app.workers.queue import JobQueue, QueuedJob
from app.workers.subprocess_runner import run_conversion_in_subprocess

logger = logging.getLogger(__name__)
_ZIP_FORMATS = frozenset({"docx", "xlsx", "pptx", "odt", "ods", "odp", "epub", "zip"})


@dataclass(slots=True)
class _RunOutcome:
    output_path: str
    outputs: list[dict[str, Any]] = field(default_factory=list)
    warnings: list[dict[str, str]] = field(default_factory=list)
    original_size_bytes: int = 0
    output_size_bytes: int = 0
    output_filename: str = ""


class JobRunner:
    """Processes queued conversion jobs one at a time with bounded retries."""

    def __init__(
        self,
        *,
        queue: JobQueue,
        registry: ConverterRegistry,
        storage_factory: Callable[[], StorageService],
        job_service_factory: Callable[[], JobService],
        timeout_seconds: int = 120,
        max_retries: int = 2,
        retry_backoff_seconds: float = 1.0,
        poll_interval_seconds: float = 2.0,
        use_subprocess: bool = True,
    ) -> None:
        self._queue = queue
        self._registry = registry
        self._storage_factory = storage_factory
        self._job_service_factory = job_service_factory
        self._timeout_seconds = timeout_seconds
        self._max_retries = max_retries
        self._retry_backoff_seconds = retry_backoff_seconds
        self._poll_interval_seconds = poll_interval_seconds
        self._use_subprocess = use_subprocess
        self._task: asyncio.Task[None] | None = None
        self._stopping = False
        self._current_job_id: UUID | None = None

    async def start_with_recovery(self) -> None:
        """Recover any stuck 'processing' jobs on startup, then start the worker loop."""
        try:
            jobs = self._job_service_factory()
            recovered = await jobs.recover_stuck_jobs()
            if recovered:
                logger.info("Recovered %d stuck processing job(s) on startup.", recovered)
        except SupabaseConfigError:
            logger.debug("Supabase unconfigured; skipping startup job recovery.")
        except Exception:
            logger.exception("Failed to recover stuck jobs on startup.")
        self.start()

    def start(self) -> None:
        """Start the background worker loop if not already running."""
        if self._task is None or self._task.done():
            self._stopping = False
            self._task = asyncio.create_task(self._run_loop(), name="job-runner")

    async def stop(self) -> None:
        """Gracefully stop the worker loop and requeue any in-flight job on SIGTERM."""
        self._stopping = True
        in_flight_id = self._current_job_id
        if self._task is not None and not self._task.done():
            self._task.cancel()
            try:
                await self._task
            except asyncio.CancelledError:
                pass
        if in_flight_id is not None:
            try:
                jobs = self._job_service_factory()
                await jobs.requeue_job(
                    in_flight_id,
                    "Worker shut down gracefully; job requeued.",
                )
                logger.info("Requeued in-flight job %s on shutdown.", in_flight_id)
            except Exception:
                logger.exception("Failed to requeue job %s on shutdown.", in_flight_id)

    async def _claim_next(self) -> QueuedJob | None:
        in_mem = self._queue.try_get_nowait()
        if in_mem is not None:
            return in_mem
        try:
            jobs = self._job_service_factory()
            row = await jobs.claim_next_job()
        except SupabaseConfigError:
            return None
        except Exception:
            logger.exception("Error polling Postgres job queue.")
            return None
        if not row:
            return None

        job_uuid = UUID(str(row["id"]))
        raw_opts = row.get("options")
        persisted_opts = dict(raw_opts or {}) if isinstance(raw_opts, dict) else {}
        requires_secret = bool(persisted_opts.pop("_needs_ephemeral_input", False))
        secrets = self._queue.pop_job_secrets(job_uuid)
        legacy_opts = self._queue.pop_job_options(job_uuid)

        if requires_secret and not secrets and "password" not in legacy_opts:
            await jobs.mark_failed(
                job_uuid,
                "The server restarted. Please try again.",
                error_code=ErrorCode.JOB_INTERRUPTED,
            )
            return None

        merged_opts = {**persisted_opts, **legacy_opts, **secrets}
        raw_input_paths = row.get("input_paths")
        input_paths = (
            [str(p) for p in raw_input_paths]
            if isinstance(raw_input_paths, list) and raw_input_paths
            else [str(row["input_path"])]
        )

        return QueuedJob(
            job_id=job_uuid,
            input_path=row["input_path"],
            input_paths=input_paths,
            source_format=row["source_format"],
            target_format=row["target_format"],
            original_filename=row["original_filename"],
            size_bytes=int(row.get("size_bytes", 0)),
            options=merged_opts,
            attempts=int(row.get("attempts", 1)),
            max_attempts=int(row.get("max_attempts", 3)),
        )

    async def _run_loop(self) -> None:
        """Continuously claim and process jobs from the persistent Postgres queue."""
        while not self._stopping:
            job = await self._claim_next()
            if job is None:
                await self._queue.wait_for_wakeup(self._poll_interval_seconds)
                continue

            self._current_job_id = job.job_id
            try:
                async with self._queue.conversion_semaphore:
                    await self.process_job(job)
            except asyncio.CancelledError:
                raise
            except Exception:
                logger.exception("Unexpected worker error for job %s", job.job_id)
            finally:
                self._current_job_id = None
                self._queue.task_done()

    async def process_job(self, job: QueuedJob) -> None:
        """Execute a single job with retry policy, timeout, and temp-dir cleanup."""
        jobs = self._job_service_factory()
        storage = self._storage_factory()

        converter = self._registry.get_converter(job.source_format, job.target_format)
        if converter is None:
            metrics.increment_status("failed")
            await jobs.mark_failed(
                job.job_id,
                f"No converter available for {job.source_format} -> {job.target_format}.",
                error_code=ErrorCode.UNSUPPORTED_FORMAT,
            )
            job.options.clear()
            return

        metrics.increment_status("processing")
        await jobs.mark_processing(job.job_id)
        started = time.perf_counter()

        attempt = 0
        try:
            while True:
                attempt += 1
                try:
                    outcome = await asyncio.wait_for(
                        self._execute_once(job, converter, storage),
                        timeout=self._timeout_seconds,
                    )
                    await jobs.mark_done(
                        job.job_id,
                        outcome.output_path,
                        outputs=outcome.outputs,
                        warnings=outcome.warnings,
                        original_size_bytes=outcome.original_size_bytes,
                        output_size_bytes=outcome.output_size_bytes,
                        output_filename=outcome.output_filename,
                    )
                    metrics.increment_status("done")
                    metrics.record_duration(time.perf_counter() - started)
                    logger.info("Job %s completed on attempt %d", job.job_id, attempt)
                    return
                except asyncio.TimeoutError:
                    msg = f"Conversion timed out after {self._timeout_seconds}s."
                    logger.warning("Job %s timed out (attempt %d)", job.job_id, attempt)
                    await jobs.mark_failed(
                        job.job_id, msg, error_code=ErrorCode.CONVERSION_TIMEOUT
                    )
                    metrics.increment_status("failed")
                    metrics.record_duration(time.perf_counter() - started)
                    return
                except (StorageError, ConversionError) as exc:
                    is_retryable = isinstance(exc, StorageError) or exc.retryable
                    if is_retryable and attempt <= self._max_retries:
                        delay = self._retry_backoff_seconds * (2 ** (attempt - 1))
                        logger.warning(
                            "Retryable error on job %s (attempt %d/%d): %s",
                            job.job_id,
                            attempt,
                            self._max_retries + 1,
                            exc,
                        )
                        await asyncio.sleep(delay)
                        continue
                    err_code, friendly = map_exception_to_error_code(str(exc))
                    logger.error(
                        "Job %s failed permanently (%s): %s",
                        job.job_id,
                        err_code,
                        friendly,
                    )
                    await jobs.mark_failed(job.job_id, friendly, error_code=err_code)
                    metrics.increment_status("failed")
                    metrics.record_duration(time.perf_counter() - started)
                    return
                except Exception as exc:
                    err_code, friendly = map_exception_to_error_code(str(exc))
                    logger.exception("Job %s failed with unexpected error", job.job_id)
                    await jobs.mark_failed(job.job_id, friendly, error_code=err_code)
                    metrics.increment_status("failed")
                    metrics.record_duration(time.perf_counter() - started)
                    return
        finally:
            job.options.pop("password", None)

    async def _execute_once(
        self,
        job: QueuedJob,
        converter: Any,
        storage: StorageService,
    ) -> _RunOutcome:
        """Download inputs sequentially, run converter, validate output sizes, and upload."""
        settings = get_settings()
        async with job_temp_dir(str(job.job_id)) as tmp_dir:
            ordered_remotes = list(job.input_paths) if job.input_paths else [job.input_path]
            effective_options = dict(job.options)
            raw_extra = effective_options.pop("extra_input_paths", None)
            if isinstance(raw_extra, list):
                for item in raw_extra:
                    s = str(item).strip()
                    if s and s not in ordered_remotes:
                        ordered_remotes.append(s)

            local_files: list[Path] = []
            for idx, remote_path in enumerate(ordered_remotes):
                ext = Path(remote_path).suffix.lower().lstrip(".") or job.source_format
                local_path = tmp_dir / (
                    f"input.{job.source_format}" if idx == 0 else f"input_{idx}.{ext}"
                )
                await storage.download_to_file(remote_path, local_path)
                local_files.append(local_path)

            input_file = local_files[0]
            if len(local_files) > 1:
                effective_options["extra_input_paths"] = [str(p) for p in local_files[1:]]
                if job.source_format == "pdf" and job.target_format == "pdf":
                    effective_options.setdefault("action", "merge")

            output_file = tmp_dir / f"output.{job.target_format}"

            if job.source_format in _ZIP_FORMATS:
                try:
                    validate_zip_safety(
                        input_file,
                        max_uncompressed_bytes=settings.max_zip_uncompressed_mb * 1024 * 1024,
                        max_ratio=settings.max_zip_ratio,
                    )
                except ZipBombError as exc:
                    raise ConversionError(str(exc), retryable=False) from exc
            try:
                await scan_file_with_clamav(input_file, settings)
            except MalwareDetectedError as exc:
                raise ConversionError(str(exc), retryable=False) from exc

            try:
                if self._use_subprocess:
                    result: ConversionResult = await run_conversion_in_subprocess(
                        input_path=input_file,
                        output_path=output_file,
                        source_format=job.source_format,
                        target_format=job.target_format,
                        options=effective_options,
                        timeout_seconds=self._timeout_seconds,
                        cpu_limit_seconds=settings.subprocess_cpu_limit_seconds,
                        memory_limit_mb=settings.subprocess_memory_limit_mb,
                    )
                else:
                    result = await converter.convert(input_file, output_file, effective_options)
            finally:
                effective_options.pop("password", None)

            max_output_bytes = settings.max_file_size_mb * 1024 * 1024
            stem = Path(job.original_filename).stem or "result"
            prefix = _date_prefix_from_input(job.input_path)
            action = str(effective_options.get("action", "")).lower()

            # Multi-output handling with OUTPUT_ZIP_THRESHOLD
            candidate_outputs = (
                [p for p in result.output_paths if p.exists()]
                if result.output_paths
                else []
            )
            if len(candidate_outputs) > 1:
                if len(candidate_outputs) > settings.output_zip_threshold:
                    zip_path = tmp_dir / f"{stem}.zip"
                    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
                        for f in candidate_outputs:
                            zf.write(f, arcname=f.name)
                    candidate_outputs = [zip_path]
                else:
                    uploaded_outputs: list[dict[str, Any]] = []
                    total_out_bytes = 0
                    for f in candidate_outputs:
                        f_size = f.stat().st_size
                        if f_size > max_output_bytes:
                            raise ConversionError(
                                f"Output '{f.name}' exceeds the "
                                f"{settings.max_file_size_mb} MB limit.",
                                retryable=False,
                            )
                        remote = f"{prefix}/{job.job_id}/{f.name}"
                        await storage.upload_from_file(remote, f)
                        uploaded_outputs.append(
                            {"name": f.name, "size_bytes": f_size, "path": remote}
                        )
                        total_out_bytes += f_size
                    return _RunOutcome(
                        output_path=uploaded_outputs[0]["path"],
                        outputs=uploaded_outputs,
                        warnings=[{"code": "best_effort", "message": w} for w in result.warnings],
                        original_size_bytes=job.size_bytes,
                        output_size_bytes=total_out_bytes,
                        output_filename=uploaded_outputs[0]["name"],
                    )

            actual_output: Path = candidate_outputs[0] if candidate_outputs else result.output_path
            if not actual_output.exists():
                raise ConversionError("Converter completed without producing an output file.")

            out_size = actual_output.stat().st_size
            if out_size > max_output_bytes:
                raise ConversionError(
                    f"Output file exceeds the {settings.max_file_size_mb} MB limit.",
                    retryable=False,
                )

            actual_ext = actual_output.suffix.lstrip(".") or job.target_format
            out_name = "merged.pdf" if action == "merge" else f"{stem}.{actual_ext}"
            remote_output_path = f"{prefix}/{job.job_id}/{out_name}"
            await storage.upload_from_file(remote_output_path, actual_output)

            return _RunOutcome(
                output_path=remote_output_path,
                outputs=[{"name": out_name, "size_bytes": out_size, "path": remote_output_path}],
                warnings=[{"code": "best_effort", "message": w} for w in result.warnings],
                original_size_bytes=job.size_bytes,
                output_size_bytes=out_size,
                output_filename=out_name,
            )


def _date_prefix_from_input(input_path: str) -> str:
    """Preserve YYYY/MM/DD prefix if present, otherwise return 'results'."""
    parts = input_path.split("/")
    if len(parts) >= 3 and all(p.isdigit() for p in parts[:3]):
        return "/".join(parts[:3])
    return "results"
