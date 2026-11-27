"""Background conversion runner with timeouts, retries, and temp cleanup."""

import asyncio
import logging
import time
from collections.abc import Callable
from pathlib import Path
from uuid import UUID

from app.converters.base import ConversionError
from app.converters.registry import ConverterRegistry
from app.core.config import get_settings
from app.core.limits import ZipBombError, validate_zip_safety
from app.core.metrics import metrics
from app.core.security import MalwareDetectedError, scan_file_with_clamav
from app.services.job_service import JobService
from app.services.storage_service import StorageError, StorageService
from app.services.supabase_client import SupabaseConfigError
from app.utils.temp_files import job_temp_dir
from app.workers.queue import JobQueue, QueuedJob
from app.workers.subprocess_runner import run_conversion_in_subprocess

logger = logging.getLogger(__name__)
_ZIP_FORMATS = frozenset({"docx", "xlsx", "pptx", "odt", "ods", "odp", "epub", "zip"})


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
        return QueuedJob(
            job_id=job_uuid,
            input_path=row["input_path"],
            source_format=row["source_format"],
            target_format=row["target_format"],
            original_filename=row["original_filename"],
            options=self._queue.pop_job_options(job_uuid),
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
            )
            return

        metrics.increment_status("processing")
        await jobs.mark_processing(job.job_id)
        started = time.perf_counter()

        attempt = 0
        while True:
            attempt += 1
            try:
                output_path = await asyncio.wait_for(
                    self._execute_once(job, converter, storage),
                    timeout=self._timeout_seconds,
                )
                await jobs.mark_done(job.job_id, output_path)
                metrics.increment_status("done")
                metrics.record_duration(time.perf_counter() - started)
                logger.info("Job %s completed on attempt %d", job.job_id, attempt)
                return
            except asyncio.TimeoutError:
                msg = f"Conversion timed out after {self._timeout_seconds}s."
                logger.warning("Job %s timed out (attempt %d)", job.job_id, attempt)
                await jobs.mark_failed(job.job_id, msg)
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
                logger.error("Job %s failed permanently: %s", job.job_id, exc)
                await jobs.mark_failed(job.job_id, str(exc))
                metrics.increment_status("failed")
                metrics.record_duration(time.perf_counter() - started)
                return
            except Exception as exc:
                logger.exception("Job %s failed with unexpected error", job.job_id)
                await jobs.mark_failed(job.job_id, f"Conversion failed: {exc}")
                metrics.increment_status("failed")
                metrics.record_duration(time.perf_counter() - started)
                return

    async def _execute_once(
        self,
        job: QueuedJob,
        converter,
        storage: StorageService,
    ) -> str:
        """Download input, run converter in an isolated temp dir, and upload result."""
        async with job_temp_dir(str(job.job_id)) as tmp_dir:
            input_file = tmp_dir / f"input.{job.source_format}"
            output_file = tmp_dir / f"output.{job.target_format}"

            await storage.download_to_file(job.input_path, input_file)
            effective_options = dict(job.options)
            raw_extra = effective_options.get("extra_input_paths")
            if isinstance(raw_extra, list) and raw_extra:
                local_extras: list[str] = []
                for idx, extra_remote in enumerate(raw_extra, start=1):
                    extra_local = tmp_dir / f"extra_{idx}.{job.source_format}"
                    await storage.download_to_file(str(extra_remote), extra_local)
                    local_extras.append(str(extra_local))
                effective_options["extra_input_paths"] = local_extras
                effective_options.setdefault("action", "merge")
            settings = get_settings()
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

            if self._use_subprocess:
                result = await run_conversion_in_subprocess(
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

            actual_output: Path = result.output_path
            if not actual_output.exists():
                raise ConversionError("Converter completed without producing an output file.")

            stem = Path(job.original_filename).stem or "result"
            prefix = _date_prefix_from_input(job.input_path)
            remote_output_path = f"{prefix}/{job.job_id}/{stem}.{job.target_format}"
            await storage.upload_from_file(remote_output_path, actual_output)
            return remote_output_path


def _date_prefix_from_input(input_path: str) -> str:
    """Preserve YYYY/MM/DD prefix if present, otherwise return 'results'."""
    parts = input_path.split("/")
    if len(parts) >= 3 and all(p.isdigit() for p in parts[:3]):
        return "/".join(parts[:3])
    return "results"
