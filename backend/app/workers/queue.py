"""Concurrency and wakeup coordinator for the Postgres-backed job queue."""

import asyncio
from dataclasses import dataclass, field
from typing import Any
from uuid import UUID


@dataclass(slots=True)
class QueuedJob:
    """In-flight job payload passed to JobRunner."""

    job_id: UUID
    input_path: str
    source_format: str
    target_format: str
    original_filename: str
    input_paths: list[str] = field(default_factory=list)
    size_bytes: int = 0
    options: dict[str, Any] = field(default_factory=dict)
    attempts: int = 1
    max_attempts: int = 3


class JobQueue:
    """Coordinates single-conversion concurrency (Semaphore(1)) and instant wakeups."""

    def __init__(self, maxsize: int = 100) -> None:
        self._maxsize = maxsize
        self._queue: asyncio.Queue[QueuedJob] | None = None
        self._semaphore: asyncio.Semaphore | None = None
        self._wakeup_event: asyncio.Event | None = None
        self._job_options: dict[UUID, dict[str, Any]] = {}
        self._job_secrets: dict[UUID, dict[str, Any]] = {}

    def set_job_secrets(self, job_id: UUID, secrets: dict[str, Any]) -> None:
        """Store memory-only secret options (e.g. passwords); never persisted to DB."""
        if secrets:
            self._job_secrets[job_id] = dict(secrets)

    def pop_job_secrets(self, job_id: UUID) -> dict[str, Any]:
        """Retrieve and immediately remove memory-only secrets for a claimed job."""
        return self._job_secrets.pop(job_id, {})

    def set_job_options(self, job_id: UUID, options: dict[str, Any]) -> None:
        """Store per-job options in memory (legacy/test helper)."""
        if options:
            self._job_options[job_id] = dict(options)

    def pop_job_options(self, job_id: UUID) -> dict[str, Any]:
        """Retrieve and remove stored options for a claimed job."""
        return self._job_options.pop(job_id, {})

    def _ensure_queue(self) -> asyncio.Queue[QueuedJob]:
        if self._queue is None:
            self._queue = asyncio.Queue(maxsize=self._maxsize)
        return self._queue

    def _ensure_event(self) -> asyncio.Event:
        if self._wakeup_event is None:
            self._wakeup_event = asyncio.Event()
        return self._wakeup_event

    @property
    def conversion_semaphore(self) -> asyncio.Semaphore:
        """Lazily bind Semaphore(1) to the active event loop."""
        if self._semaphore is None:
            self._semaphore = asyncio.Semaphore(1)
        return self._semaphore

    def notify_new_job(self) -> None:
        """Wake the Postgres-polling worker immediately when a new job is inserted."""
        self._ensure_event().set()

    async def wait_for_wakeup(self, timeout_seconds: float) -> None:
        """Wait for a wakeup signal or until poll timeout expires."""
        event = self._ensure_event()
        try:
            await asyncio.wait_for(event.wait(), timeout=timeout_seconds)
        except asyncio.TimeoutError:
            pass
        finally:
            event.clear()

    async def enqueue(self, job: QueuedJob) -> None:
        """Optional in-memory enqueue (used by unit tests) + wakeup."""
        await self._ensure_queue().put(job)
        self.notify_new_job()

    def try_get_nowait(self) -> QueuedJob | None:
        """Pop an in-memory queued item if present (used in unit tests)."""
        if self._queue is None or self._queue.empty():
            return None
        return self._queue.get_nowait()

    def task_done(self) -> None:
        """Mark an in-memory queued item done if the queue was used."""
        if self._queue is not None:
            try:
                self._queue.task_done()
            except ValueError:
                pass

    def qsize(self) -> int:
        """Return the approximate number of in-memory pending jobs."""
        return self._queue.qsize() if self._queue is not None else 0
