"""Steps 8 & 10 tests: /ready, /metrics-lite, and chaos/load resilience."""

from pathlib import Path
from unittest.mock import AsyncMock, patch
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.converters.base import BaseConverter, ConversionError, ConversionResult
from app.converters.registry import ConverterRegistry
from app.core.config import Settings
from app.main import create_app
from app.services.storage_service import StorageError
from app.workers.queue import JobQueue, QueuedJob
from app.workers.runner import JobRunner
from tests.test_converter_framework import InMemoryJobs, InMemoryStorage


class FailingConverter(BaseConverter):
    """Test converter that always raises a non-retryable ConversionError."""

    name = "failing_test"

    def supported_pairs(self) -> set[tuple[str, str]]:
        return {("png", "jpg")}

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options=None,
    ) -> ConversionResult:
        raise ConversionError("Simulated crash")


def test_ready_and_metrics_lite_endpoints(test_settings: Settings) -> None:
    """GET /ready and GET /metrics-lite return expected health/resource fields."""
    app = create_app(settings=test_settings)
    with TestClient(app) as client:
        ready_resp = client.get("/ready")
        metrics_resp = client.get("/metrics-lite")

    assert ready_resp.status_code == 200
    assert ready_resp.json()["status"] == "ready"

    assert metrics_resp.status_code == 200
    body = metrics_resp.json()
    assert body["process_rss_mb"] > 0
    assert body["free_disk_mb"] > 0
    assert "jobs_by_status" in body


@pytest.mark.anyio
async def test_chaos_oom_and_supabase_failure_do_not_crash_runner() -> None:
    """Runner handles subprocess OOM and persistent StorageError without crashing."""
    registry = ConverterRegistry()
    registry.register(FailingConverter())

    jobs_oom = InMemoryJobs()
    runner_oom = JobRunner(
        queue=JobQueue(),
        registry=registry,
        storage_factory=lambda: InMemoryStorage(),  # type: ignore[arg-type]
        job_service_factory=lambda: jobs_oom,  # type: ignore[arg-type]
        use_subprocess=True,
    )
    with patch(
        "app.workers.runner.run_conversion_in_subprocess",
        new=AsyncMock(side_effect=ConversionError("Conversion ran out of memory (limit 350 MB).")),
    ):
        await runner_oom.process_job(
            QueuedJob(
                job_id=uuid4(),
                input_path="2026/11/27/abc/img.png",
                source_format="png",
                target_format="jpg",
                original_filename="img.png",
            )
        )
    assert jobs_oom.statuses == ["processing", "failed"]
    assert "out of memory" in (jobs_oom.error_message or "")

    class BrokenStorage:
        async def download_to_file(self, object_path: str, destination: Path) -> None:
            raise StorageError("Supabase 502 Bad Gateway")

    jobs_supa = InMemoryJobs()
    runner_supa = JobRunner(
        queue=JobQueue(),
        registry=registry,
        storage_factory=lambda: BrokenStorage(),  # type: ignore[arg-type,return-value]
        job_service_factory=lambda: jobs_supa,  # type: ignore[arg-type]
        max_retries=1,
        retry_backoff_seconds=0.01,
    )
    await runner_supa.process_job(
        QueuedJob(
            job_id=uuid4(),
            input_path="2026/11/27/abc/img.png",
            source_format="png",
            target_format="jpg",
            original_filename="img.png",
        )
    )
    assert jobs_supa.statuses == ["processing", "failed"]
    assert "Supabase 502" in (jobs_supa.error_message or "")


def test_concurrent_requests_keep_api_responsive(test_settings: Settings) -> None:
    """Burst of concurrent /health, /formats, and /metrics-lite requests succeeds."""
    from concurrent.futures import ThreadPoolExecutor

    app = create_app(settings=test_settings)
    with TestClient(app) as client:
        def _hit(path: str) -> int:
            return client.get(path).status_code

        paths = ["/health", "/formats", "/metrics-lite"] * 10
        with ThreadPoolExecutor(max_workers=10) as pool:
            codes = list(pool.map(_hit, paths))

    assert all(code == 200 for code in codes)
