"""Comprehensive tests for multi-input, multi-output, secrets redaction, and operations."""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.api.deps import get_job_service, get_storage_service
from app.converters.base import BaseConverter, ConversionResult
from app.converters.registry import ConverterRegistry
from app.core.config import Settings
from app.core.operations import ErrorCode
from app.core.secrets import RedactingFilter, redact_sentry_event, strip_secrets
from app.main import create_app
from app.schemas.jobs import JobStatus
from app.services.cleanup_service import CleanupService
from app.workers.queue import JobQueue, QueuedJob
from app.workers.runner import JobRunner


class _FakeStorage:
    def __init__(self, header: bytes = b"%PDF-1.4\n") -> None:
        self.header = header
        self.uploaded: dict[str, bytes] = {}
        self.deleted: list[tuple[str, list[str]]] = []

    async def read_upload_header(self, object_path: str, max_bytes: int = 8192) -> bytes:
        return self.header[:max_bytes]

    async def create_signed_download_url(
        self, bucket: str, object_path: str, expires_in_seconds: int = 3600
    ) -> str:
        return f"https://signed.example/{bucket}/{object_path}"

    async def download_to_file(self, object_path: str, destination: Path, **_: Any) -> None:
        ext = Path(object_path).suffix.lower()
        if ext == ".png":
            destination.write_bytes(b"\x89PNG\r\n\x1a\n")
        elif ext in {".jpg", ".jpeg"}:
            destination.write_bytes(b"\xff\xd8\xff\xe0")
        else:
            destination.write_bytes(b"%PDF-1.4\n")

    async def upload_from_file(self, object_path: str, source: Path, **_: Any) -> None:
        self.uploaded[object_path] = source.read_bytes()


class _FakeJobService:
    def __init__(self) -> None:
        self.rows: dict[str, dict[str, Any]] = {}

    async def count_queued_jobs(self) -> int:
        return 0

    async def create_job(self, **kwargs: Any) -> dict[str, Any]:
        jid = str(uuid4())
        now = datetime.now(timezone.utc)
        row = {
            "id": jid,
            "status": JobStatus.QUEUED.value,
            "input_path": kwargs["input_path"],
            "input_paths": kwargs.get("input_paths", [kwargs["input_path"]]),
            "options": strip_secrets(kwargs.get("options")),
            "output_path": None,
            "outputs": [],
            "source_format": kwargs["source_format"],
            "target_format": kwargs["target_format"],
            "original_filename": kwargs["original_filename"],
            "size_bytes": kwargs["size_bytes"],
            "original_size_bytes": kwargs["size_bytes"],
            "output_size_bytes": None,
            "output_filename": None,
            "error_message": None,
            "error_code": None,
            "warnings": [],
            "created_at": now.isoformat(),
            "started_at": None,
            "finished_at": None,
            "expires_at": (now + timedelta(hours=24)).isoformat(),
            "attempts": 0,
            "max_attempts": kwargs.get("max_attempts", 3),
        }
        self.rows[jid] = row
        return row

    async def get_job(self, job_id: Any) -> dict[str, Any]:
        return self.rows[str(job_id)]

    async def mark_processing(self, job_id: Any) -> None:
        self.rows[str(job_id)]["status"] = JobStatus.PROCESSING.value

    async def mark_done(self, job_id: Any, output_path: str, **kwargs: Any) -> None:
        r = self.rows[str(job_id)]
        r["status"] = JobStatus.DONE.value
        r["output_path"] = output_path
        r.update({k: v for k, v in kwargs.items() if v is not None})

    async def mark_failed(self, job_id: Any, error_message: str, **kwargs: Any) -> None:
        r = self.rows[str(job_id)]
        r["status"] = JobStatus.FAILED.value
        r["error_message"] = error_message
        if kwargs.get("error_code"):
            r["error_code"] = kwargs["error_code"]

    async def claim_next_job(self) -> dict[str, Any] | None:
        for r in self.rows.values():
            if r["status"] == JobStatus.QUEUED.value:
                return r
        return None


def _make_client(
    storage: _FakeStorage | None = None,
    job_service: _FakeJobService | None = None,
    settings: Settings | None = None,
) -> tuple[TestClient, _FakeStorage, _FakeJobService]:
    st = storage or _FakeStorage()
    js = job_service or _FakeJobService()
    cfg = settings or Settings(
        max_memory_percent=99.9,
        min_free_memory_mb=1,
        min_free_disk_mb=1,
        max_files_per_job=3,
        max_total_mb_per_job=10,
    )
    app = create_app(settings=cfg)
    app.dependency_overrides[get_storage_service] = lambda: st
    app.dependency_overrides[get_job_service] = lambda: js
    return TestClient(app), st, js


def test_multi_input_job_and_limits() -> None:
    client, _, js = _make_client()

    # Happy path with input_paths ordered list
    resp = client.post(
        "/jobs",
        json={
            "input_paths": ["2026/11/29/a.pdf", "2026/11/29/b.pdf"],
            "original_filename": "a.pdf",
            "size_bytes": 2048,
            "target_format": "pdf",
            "options": {"action": "merge"},
        },
    )
    assert resp.status_code == 201
    data = resp.json()
    assert data["input_paths"] == ["2026/11/29/a.pdf", "2026/11/29/b.pdf"]
    assert js.rows[data["id"]]["options"]["action"] == "merge"

    # Too many files -> 422 TOO_MANY_FILES
    resp_many = client.post(
        "/jobs",
        json={
            "input_paths": ["1.pdf", "2.pdf", "3.pdf", "4.pdf"],
            "original_filename": "1.pdf",
            "size_bytes": 1024,
            "target_format": "pdf",
        },
    )
    assert resp_many.status_code == 422
    assert resp_many.json()["error"]["code"] == ErrorCode.TOO_MANY_FILES

    # Total size exceeded -> 422 TOTAL_SIZE_EXCEEDED
    resp_big = client.post(
        "/jobs",
        json={
            "input_paths": ["1.pdf", "2.pdf"],
            "original_filename": "1.pdf",
            "size_bytes": 11 * 1024 * 1024,
            "target_format": "pdf",
        },
    )
    assert resp_big.status_code == 422
    assert resp_big.json()["error"]["code"] == ErrorCode.TOTAL_SIZE_EXCEEDED


def test_pre_queue_option_validation_returns_422() -> None:
    client, _, _ = _make_client()

    # Invalid page range
    r1 = client.post(
        "/jobs",
        json={
            "input_path": "a.pdf",
            "original_filename": "a.pdf",
            "size_bytes": 512,
            "target_format": "pdf",
            "options": {"action": "extract", "pages": "5-2"},
        },
    )
    assert r1.status_code == 422
    assert r1.json()["error"]["code"] == ErrorCode.INVALID_PAGE_RANGE
    assert r1.json()["error"]["details"]["field"] == "pages"

    # Missing password for protect
    r2 = client.post(
        "/jobs",
        json={
            "input_path": "a.pdf",
            "original_filename": "a.pdf",
            "size_bytes": 512,
            "target_format": "pdf",
            "options": {"action": "protect", "password": ""},
        },
    )
    assert r2.status_code == 422
    assert r2.json()["error"]["code"] == ErrorCode.PASSWORD_REQUIRED


def test_formats_returns_operations_limits_and_best_effort() -> None:
    client, _, _ = _make_client()
    resp = client.get("/formats")
    assert resp.status_code == 200
    body = resp.json()
    assert "limits" in body and "pdf" in body["limits"]
    assert "operations" in body
    op_ids = {op["id"] for op in body["operations"]}
    assert {"merge_pdf", "split_pdf", "rotate_pdf", "compress_pdf", "protect_pdf"}.issubset(op_ids)
    pptx_docx = [p for p in body["pairs"] if p["source"] == "pptx" and p["target"] == "docx"]
    assert pptx_docx and pptx_docx[0]["best_effort"] is True


def test_password_redaction_in_db_logs_and_sentry() -> None:
    client, _, js = _make_client()
    secret = "TopSecretPass99!"
    resp = client.post(
        "/jobs",
        json={
            "input_path": "a.pdf",
            "original_filename": "a.pdf",
            "size_bytes": 512,
            "target_format": "pdf",
            "options": {"action": "protect", "password": secret},
        },
    )
    assert resp.status_code == 201
    jid = resp.json()["id"]
    # Password MUST NOT appear in DB row or API response
    assert secret not in str(js.rows[jid])
    assert secret not in resp.text
    assert js.rows[jid]["options"].get("_needs_ephemeral_input") is True

    # Log filter redacts password=...
    filt = RedactingFilter()
    rec = logging.LogRecord("test", logging.INFO, "", 0, f"failed password={secret}", (), None)
    filt.filter(rec)
    assert secret not in rec.getMessage()

    # Sentry hook redacts password/token/authorization keys
    scrubbed = redact_sentry_event({"extra": {"password": secret, "authorization": "Bearer abc"}})
    assert secret not in str(scrubbed)
    assert "Bearer abc" not in str(scrubbed)


@pytest.mark.anyio
async def test_restart_loses_secret_fails_with_job_interrupted() -> None:
    js = _FakeJobService()
    row = await js.create_job(
        input_path="a.pdf",
        options={"action": "protect", "_needs_ephemeral_input": True},
        source_format="pdf",
        target_format="pdf",
        original_filename="a.pdf",
        size_bytes=512,
        client_ip_hash="h",
        ttl_hours=24,
    )
    # Simulate fresh JobQueue after restart (no secrets in memory)
    runner = JobRunner(
        queue=JobQueue(),
        registry=ConverterRegistry(),
        storage_factory=lambda: _FakeStorage(),  # type: ignore[return-value]
        job_service_factory=lambda: js,  # type: ignore[return-value]
        use_subprocess=False,
    )
    claimed = await runner._claim_next()
    assert claimed is None
    updated = await js.get_job(row["id"])
    assert updated["status"] == JobStatus.FAILED.value
    assert updated["error_code"] == ErrorCode.JOB_INTERRUPTED
    assert "server restarted" in updated["error_message"].lower()


@pytest.mark.anyio
async def test_multi_output_zip_threshold_and_individual_files() -> None:
    class _MultiOutConverter(BaseConverter):
        name = "multi_out"

        def __init__(self, count: int) -> None:
            self._count = count

        def supported_pairs(self) -> set[tuple[str, str]]:
            return {("pdf", "png")}

        async def convert(
            self,
            input_path: Path,
            output_path: Path,
            options: dict[str, Any] | None = None,
        ) -> ConversionResult:
            paths = []
            for i in range(1, self._count + 1):
                p = output_path.parent / f"page_{i}.png"
                p.write_bytes(b"\x89PNG\r\n\x1a\n")
                paths.append(p)
            return ConversionResult(output_path=paths[0], output_paths=paths)

    # Below threshold (2 <= 5): individual outputs returned
    js1 = _FakeJobService()
    st1 = _FakeStorage()
    reg1 = ConverterRegistry()
    reg1.register(_MultiOutConverter(2))
    runner1 = JobRunner(
        queue=JobQueue(),
        registry=reg1,
        storage_factory=lambda: st1,  # type: ignore[return-value]
        job_service_factory=lambda: js1,  # type: ignore[return-value]
        use_subprocess=False,
    )
    r1 = await js1.create_job(
        input_path="2026/11/29/doc.pdf",
        source_format="pdf",
        target_format="png",
        original_filename="doc.pdf",
        size_bytes=100,
        client_ip_hash="h",
        ttl_hours=24,
    )
    await runner1.process_job(
        QueuedJob(
            job_id=r1["id"],  # type: ignore[arg-type]
            input_path="2026/11/29/doc.pdf",
            input_paths=["2026/11/29/doc.pdf"],
            source_format="pdf",
            target_format="png",
            original_filename="doc.pdf",
            size_bytes=100,
        )
    )
    done1 = await js1.get_job(r1["id"])
    assert done1["status"] == JobStatus.DONE.value
    assert len(done1["outputs"]) == 2

    # Above threshold (7 > 5): zipped into single zip
    js2 = _FakeJobService()
    st2 = _FakeStorage()
    reg2 = ConverterRegistry()
    reg2.register(_MultiOutConverter(7))
    runner2 = JobRunner(
        queue=JobQueue(),
        registry=reg2,
        storage_factory=lambda: st2,  # type: ignore[return-value]
        job_service_factory=lambda: js2,  # type: ignore[return-value]
        use_subprocess=False,
    )
    r2 = await js2.create_job(
        input_path="2026/11/29/doc.pdf",
        source_format="pdf",
        target_format="png",
        original_filename="doc.pdf",
        size_bytes=100,
        client_ip_hash="h",
        ttl_hours=24,
    )
    await runner2.process_job(
        QueuedJob(
            job_id=r2["id"],  # type: ignore[arg-type]
            input_path="2026/11/29/doc.pdf",
            input_paths=["2026/11/29/doc.pdf"],
            source_format="pdf",
            target_format="png",
            original_filename="doc.pdf",
            size_bytes=100,
        )
    )
    done2 = await js2.get_job(r2["id"])
    assert done2["output_path"].endswith(".zip")


@pytest.mark.anyio
async def test_cleanup_deletes_multi_inputs_and_multi_outputs() -> None:
    removed: dict[str, list[str]] = {"uploads": [], "results": []}

    class _FakeResp:
        def __init__(self, data: Any) -> None:
            self.data = data

    class _FakeTable:
        def __init__(self, rows: list[dict[str, Any]]) -> None:
            self._rows = rows

        def select(self, *_: Any) -> _FakeTable:
            return self

        def neq(self, *_: Any) -> _FakeTable:
            return self

        def lte(self, *_: Any) -> _FakeTable:
            return self

        def limit(self, *_: Any) -> _FakeTable:
            return self

        def update(self, *_: Any) -> _FakeTable:
            return self

        def in_(self, *_: Any) -> _FakeTable:
            return self

        def execute(self) -> _FakeResp:
            return _FakeResp(self._rows)

    class _FakeBucket:
        def __init__(self, name: str) -> None:
            self._name = name

        def remove(self, paths: list[str]) -> None:
            removed[self._name].extend(paths)

        def list(self, *_: Any) -> list[Any]:
            return []

    class _FakeStorageApi:
        def from_(self, name: str) -> _FakeBucket:
            return _FakeBucket(name)

    class _FakeSupabase:
        def __init__(self) -> None:
            self.storage = _FakeStorageApi()
            self._rows = [
                {
                    "id": "j-exp",
                    "input_path": "u/1.pdf",
                    "input_paths": ["u/1.pdf", "u/2.pdf"],
                    "output_path": "r/out1.png",
                    "outputs": [{"path": "r/out1.png"}, {"path": "r/out2.png"}],
                }
            ]

        def table(self, *_: Any) -> _FakeTable:
            return _FakeTable(self._rows)

    svc = CleanupService(_FakeSupabase(), "uploads", "results")  # type: ignore[arg-type]
    report = await svc.run_cleanup()
    assert report.upload_files_deleted == 2
    assert report.result_files_deleted == 2
    assert set(removed["uploads"]) == {"u/1.pdf", "u/2.pdf"}
    assert set(removed["results"]) == {"r/out1.png", "r/out2.png"}


def test_formats_pairs_have_coverage_audit_support() -> None:
    """Fail if /formats lists a pair not handled by coverage_check.py fixtures."""
    from scripts.coverage_check import run_audit

    rows, _ = __import__("asyncio").run(run_audit())
    broken = [r for r in rows if r.status == "Registered+Broken"]
    assert not broken, f"Broken pairs in /formats: {broken}"
