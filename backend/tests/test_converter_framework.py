"""Phase 3 tests for ConverterRegistry, GET /formats, temp cleanup, and JobRunner."""

import asyncio
from pathlib import Path
from typing import Any
from uuid import UUID, uuid4

import pytest
from fastapi.testclient import TestClient

from app.converters.base import BaseConverter, ConversionError, ConversionResult
from app.converters.registry import ConverterRegistry
from app.core.config import Settings
from app.main import create_app
from app.utils.temp_files import job_temp_dir
from app.workers.queue import JobQueue, QueuedJob
from app.workers.runner import JobRunner


class UppercaseTextConverter(BaseConverter):
    """Test converter that uppercases .txt into .md."""

    name = "uppercase_test"

    def supported_pairs(self) -> set[tuple[str, str]]:
        return {("txt", "md")}

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        content = input_path.read_text(encoding="utf-8").upper()
        output_path.write_text(content, encoding="utf-8")
        return ConversionResult(output_path=output_path)


class FlakyConverter(BaseConverter):
    """Test converter that fails with a retryable error once, then succeeds."""

    name = "flaky_test"

    def __init__(self) -> None:
        self.calls = 0

    def supported_pairs(self) -> set[tuple[str, str]]:
        return {("txt", "md")}

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        self.calls += 1
        if self.calls == 1:
            raise ConversionError("Transient glitch", retryable=True)
        output_path.write_text("ok", encoding="utf-8")
        return ConversionResult(output_path=output_path)


class SlowConverter(BaseConverter):
    """Test converter that sleeps to trigger per-job timeout."""

    name = "slow_test"

    def supported_pairs(self) -> set[tuple[str, str]]:
        return {("txt", "md")}

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        await asyncio.sleep(2.0)
        return ConversionResult(output_path=output_path)


class InMemoryStorage:
    """Mock StorageService for runner tests."""

    def __init__(self, payload: bytes = b"hello world") -> None:
        self.payload = payload
        self.uploaded: dict[str, bytes] = {}

    async def download_to_file(self, object_path: str, destination: Path) -> None:
        destination.write_bytes(self.payload)

    async def upload_from_file(self, object_path: str, source_path: Path) -> None:
        self.uploaded[object_path] = source_path.read_bytes()


class InMemoryJobs:
    """Mock JobService tracking status transitions."""

    def __init__(self) -> None:
        self.statuses: list[str] = []
        self.output_path: str | None = None
        self.error_message: str | None = None

    async def mark_processing(self, job_id: UUID) -> None:
        self.statuses.append("processing")

    async def mark_done(self, job_id: UUID, output_path: str, **_: Any) -> None:
        self.statuses.append("done")
        self.output_path = output_path

    async def mark_failed(self, job_id: UUID, error_message: str, **_: Any) -> None:
        self.statuses.append("failed")
        self.error_message = error_message


def test_registry_and_formats_endpoint(test_settings: Settings) -> None:
    """Registry maps pairs and GET /formats exposes them for frontend/SEO."""
    registry = ConverterRegistry()
    registry.register(UppercaseTextConverter())
    app = create_app(settings=test_settings, registry=registry)

    with TestClient(app) as client:
        resp = client.get("/formats")

    assert resp.status_code == 200
    body = resp.json()
    assert body["total_pairs"] == 1
    assert body["pairs"] == [
        {
            "source": "txt",
            "target": "md",
            "converter": "uppercase_test",
            "best_effort": False,
        }
    ]
    assert body["by_source"] == {"txt": ["md"]}


@pytest.mark.anyio
async def test_job_temp_dir_cleans_up_even_on_error() -> None:
    """Temp directory is always deleted when exiting job_temp_dir."""
    created_dir: Path | None = None
    with pytest.raises(RuntimeError):
        async with job_temp_dir("test-1") as tmp_dir:
            created_dir = tmp_dir
            (tmp_dir / "temp.txt").write_text("data", encoding="utf-8")
            assert tmp_dir.exists()
            raise RuntimeError("boom")

    assert created_dir is not None
    assert not created_dir.exists()


@pytest.mark.anyio
async def test_runner_processes_job_successfully() -> None:
    """JobRunner downloads, converts, uploads, and marks job done."""
    registry = ConverterRegistry()
    registry.register(UppercaseTextConverter())
    storage = InMemoryStorage(payload=b"hello")
    jobs = InMemoryJobs()

    runner = JobRunner(
        queue=JobQueue(),
        registry=registry,
        storage_factory=lambda: storage,  # type: ignore[arg-type]
        job_service_factory=lambda: jobs,  # type: ignore[arg-type]
        timeout_seconds=10,
        max_retries=1,
        retry_backoff_seconds=0.01,
        use_subprocess=False,
    )
    job = QueuedJob(
        job_id=uuid4(),
        input_path="2026/11/27/abc/note.txt",
        source_format="txt",
        target_format="md",
        original_filename="note.txt",
    )
    await runner.process_job(job)

    assert jobs.statuses == ["processing", "done"]
    assert jobs.output_path is not None
    assert storage.uploaded[jobs.output_path] == b"HELLO"


@pytest.mark.anyio
async def test_runner_retries_transient_error_then_succeeds() -> None:
    """JobRunner retries retryable ConversionErrors up to max_retries."""
    registry = ConverterRegistry()
    flaky = FlakyConverter()
    registry.register(flaky)
    storage = InMemoryStorage()
    jobs = InMemoryJobs()

    runner = JobRunner(
        queue=JobQueue(),
        registry=registry,
        storage_factory=lambda: storage,  # type: ignore[arg-type]
        job_service_factory=lambda: jobs,  # type: ignore[arg-type]
        timeout_seconds=10,
        max_retries=2,
        retry_backoff_seconds=0.01,
        use_subprocess=False,
    )
    await runner.process_job(
        QueuedJob(
            job_id=uuid4(),
            input_path="2026/11/27/abc/note.txt",
            source_format="txt",
            target_format="md",
            original_filename="note.txt",
        )
    )

    assert flaky.calls == 2
    assert jobs.statuses == ["processing", "done"]


@pytest.mark.anyio
async def test_runner_handles_timeout_and_missing_converter() -> None:
    """JobRunner fails cleanly on timeout and on unregistered conversion pairs."""
    registry = ConverterRegistry()
    registry.register(SlowConverter())
    jobs_timeout = InMemoryJobs()

    runner = JobRunner(
        queue=JobQueue(),
        registry=registry,
        storage_factory=lambda: InMemoryStorage(),  # type: ignore[arg-type]
        job_service_factory=lambda: jobs_timeout,  # type: ignore[arg-type]
        timeout_seconds=0.05,  # type: ignore[arg-type]
        max_retries=1,
        retry_backoff_seconds=0.01,
        use_subprocess=False,
    )
    await runner.process_job(
        QueuedJob(
            job_id=uuid4(),
            input_path="2026/11/27/abc/note.txt",
            source_format="txt",
            target_format="md",
            original_filename="note.txt",
        )
    )
    assert jobs_timeout.statuses == ["processing", "failed"]
    assert jobs_timeout.error_message is not None
    assert "timed out" in jobs_timeout.error_message

    jobs_missing = InMemoryJobs()
    runner_missing = JobRunner(
        queue=JobQueue(),
        registry=ConverterRegistry(),
        storage_factory=lambda: InMemoryStorage(),  # type: ignore[arg-type]
        job_service_factory=lambda: jobs_missing,  # type: ignore[arg-type]
    )
    await runner_missing.process_job(
        QueuedJob(
            job_id=uuid4(),
            input_path="2026/11/27/abc/note.txt",
            source_format="txt",
            target_format="pdf",
            original_filename="note.txt",
        )
    )
    assert jobs_missing.statuses == ["failed"]
    assert "No converter available" in (jobs_missing.error_message or "")
