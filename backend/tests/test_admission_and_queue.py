"""Step 3 & 4 tests for admission control, per-type limits, and persistent queue."""

import asyncio
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch
from uuid import uuid4

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app.api.deps import get_job_service, get_storage_service
from app.converters.base import ConversionError
from app.converters.pdf_tools import PdfToolkitConverter
from app.converters.registry import ConverterRegistry
from app.core.config import Settings
from app.core.limits import check_memory_pressure, check_queue_capacity
from app.main import create_app
from app.workers.queue import JobQueue
from app.workers.runner import JobRunner
from tests.test_uploads_and_jobs import FakeJobService, FakeStorageService


def test_admission_control_rejects_high_memory_with_503_and_retry_after() -> None:
    """High memory pressure returns 503 with Retry-After header."""
    settings = Settings(_env_file=None, max_memory_percent=85.0, admission_retry_after_seconds=20)
    fake_mem = SimpleNamespace(percent=92.5, available=50 * 1024 * 1024)

    with patch("app.core.limits.psutil.virtual_memory", return_value=fake_mem):
        with pytest.raises(HTTPException) as exc:
            check_memory_pressure(settings)

    assert exc.value.status_code == 503
    assert exc.value.headers == {"Retry-After": "20"}


def test_admission_control_rejects_full_queue_with_503(test_settings: Settings) -> None:
    """Queue depth >= max_queue_depth rejects POST /jobs with 503 and Retry-After."""
    tight = Settings(
        _env_file=None,
        max_queue_depth=1,
        admission_retry_after_seconds=12,
        supabase_url="",
        supabase_service_role_key="",
    )
    with pytest.raises(HTTPException) as exc:
        check_queue_capacity(1, tight)
    assert exc.value.status_code == 503
    assert exc.value.headers == {"Retry-After": "12"}

    jobs = FakeJobService()
    jobs.rows["existing"] = {"status": "queued"}
    app = create_app(settings=tight)
    app.dependency_overrides[get_storage_service] = lambda: FakeStorageService()
    app.dependency_overrides[get_job_service] = lambda: jobs

    with TestClient(app, raise_server_exceptions=False) as client:
        resp = client.post(
            "/jobs",
            json={
                "input_path": "2026/11/27/abc/doc.pdf",
                "original_filename": "doc.pdf",
                "size_bytes": 1024,
                "target_format": "txt",
            },
        )
    assert resp.status_code == 503
    assert resp.headers["Retry-After"] == "12"


def test_per_type_size_timeout_and_dpi_limits(tmp_path) -> None:
    """Per-format size limits, timeouts, and PDF max DPI are enforced."""
    settings = Settings(
        _env_file=None,
        max_image_size_mb=10,
        max_text_size_mb=2,
        image_timeout_seconds=45,
        libreoffice_timeout_seconds=95,
    )
    assert settings.max_size_bytes_for_extension("png") == 10 * 1024 * 1024
    assert settings.max_size_bytes_for_extension("txt") == 2 * 1024 * 1024
    assert settings.timeout_for_source("png") == 45
    assert settings.timeout_for_source("docx") == 95

    pdf_conv = PdfToolkitConverter(enable_agpl=True, max_dpi=150)
    with pytest.raises(ConversionError, match="between 36 and 150"):
        pdf_conv._pdf_to_images(tmp_path / "in.pdf", tmp_path / "out.png", "png", {"dpi": 600})


@pytest.mark.anyio
async def test_runner_startup_recovery_and_sigterm_requeue() -> None:
    """JobRunner recovers stuck jobs on startup and requeues active job on stop()."""
    job_id = uuid4()
    fake_jobs = SimpleNamespace(
        recover_stuck_jobs=AsyncMock(return_value=2),
        claim_next_job=AsyncMock(return_value=None),
        requeue_job=AsyncMock(),
    )
    runner = JobRunner(
        queue=JobQueue(),
        registry=ConverterRegistry(),
        storage_factory=lambda: FakeStorageService(),  # type: ignore[arg-type,return-value]
        job_service_factory=lambda: fake_jobs,  # type: ignore[arg-type,return-value]
        poll_interval_seconds=0.05,
    )

    await runner.start_with_recovery()
    fake_jobs.recover_stuck_jobs.assert_awaited_once()

    # Simulate an in-flight job when SIGTERM triggers runner.stop()
    runner._current_job_id = job_id
    await asyncio.sleep(0.01)
    await runner.stop()

    fake_jobs.requeue_job.assert_awaited_once()
    called_id = fake_jobs.requeue_job.call_args.args[0]
    assert called_id == job_id
