"""API tests for /uploads/sign, /jobs, and /jobs/{id} with mocked Supabase."""

from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID, uuid4

from fastapi.testclient import TestClient

from app.api.deps import get_job_service, get_storage_service
from app.core.config import Settings
from app.main import create_app
from app.services.job_service import JobNotFoundError


class FakeStorageService:
    """In-memory mock for StorageService."""

    def __init__(self, header_bytes: bytes = b"%PDF-1.7\n...") -> None:
        self.header_bytes = header_bytes
        self.last_upload_path: str | None = None

    async def create_signed_upload_url(self, object_path: str) -> dict[str, Any]:
        self.last_upload_path = object_path
        return {
            "signed_url": f"https://supabase.example/upload/{object_path}",
            "token": "tok-123",
        }

    async def create_signed_download_url(
        self,
        bucket: str,
        object_path: str,
        expires_in_seconds: int = 3600,
    ) -> str:
        return f"https://supabase.example/download/{bucket}/{object_path}?exp={expires_in_seconds}"

    async def read_upload_header(self, object_path: str, max_bytes: int = 8192) -> bytes:
        return self.header_bytes[:max_bytes]


class FakeJobService:
    """In-memory mock for JobService."""

    def __init__(self) -> None:
        self.rows: dict[str, dict[str, Any]] = {}

    async def create_job(
        self,
        *,
        input_path: str,
        source_format: str,
        target_format: str,
        original_filename: str,
        size_bytes: int,
        client_ip_hash: str,
        ttl_hours: int,
        max_attempts: int = 3,
        **extra: Any,
    ) -> dict[str, Any]:
        job_id = str(uuid4())
        now = datetime.now(timezone.utc)
        row = {
            "id": job_id,
            "status": "queued",
            "input_path": input_path,
            "input_paths": extra.get("input_paths", [input_path]),
            "options": extra.get("options", {}),
            "output_path": None,
            "source_format": source_format,
            "target_format": target_format,
            "original_filename": original_filename,
            "size_bytes": size_bytes,
            "error_message": None,
            "created_at": now.isoformat(),
            "started_at": None,
            "finished_at": None,
            "expires_at": (now + timedelta(hours=ttl_hours)).isoformat(),
            "client_ip_hash": client_ip_hash,
            "attempts": 0,
            "max_attempts": max_attempts,
        }
        self.rows[job_id] = row
        return row

    async def count_queued_jobs(self) -> int:
        return sum(1 for r in self.rows.values() if r["status"] in ("queued", "processing"))

    async def get_job(self, job_id: UUID) -> dict[str, Any]:
        row = self.rows.get(str(job_id))
        if not row:
            raise JobNotFoundError(f"Job {job_id} was not found.")
        return row


def _make_client(
    test_settings: Settings,
    storage: FakeStorageService,
    jobs: FakeJobService,
) -> TestClient:
    app = create_app(settings=test_settings)
    app.dependency_overrides[get_storage_service] = lambda: storage
    app.dependency_overrides[get_job_service] = lambda: jobs
    return TestClient(app, raise_server_exceptions=False)


def test_sign_upload_returns_signed_url(test_settings: Settings) -> None:
    """POST /uploads/sign validates metadata and returns a signed upload URL."""
    client = _make_client(test_settings, FakeStorageService(), FakeJobService())
    response = client.post(
        "/uploads/sign",
        json={"filename": "report.pdf", "size_bytes": 2048},
    )

    assert response.status_code == 200
    body = response.json()
    assert body["upload_url"].startswith("https://supabase.example/upload/")
    assert body["bucket"] == "uploads"
    assert body["source_format"] == "pdf"
    assert body["sanitized_filename"] == "report.pdf"


def test_sign_upload_rejects_oversized_file(test_settings: Settings) -> None:
    """POST /uploads/sign rejects files exceeding MAX_FILE_SIZE_MB."""
    client = _make_client(test_settings, FakeStorageService(), FakeJobService())
    response = client.post(
        "/uploads/sign",
        json={"filename": "huge.pdf", "size_bytes": 100 * 1024 * 1024},
    )

    assert response.status_code == 400


def test_create_and_get_job_flow(test_settings: Settings) -> None:
    """POST /jobs validates magic bytes and GET /jobs/{id} returns download URL when done."""
    storage = FakeStorageService(header_bytes=b"%PDF-1.7\n...")
    jobs = FakeJobService()
    client = _make_client(test_settings, storage, jobs)

    create_resp = client.post(
        "/jobs",
        json={
            "input_path": "2026/11/27/abc/report.pdf",
            "original_filename": "report.pdf",
            "size_bytes": 2048,
            "target_format": "txt",
        },
        headers={"X-Forwarded-For": "198.51.100.42"},
    )
    assert create_resp.status_code == 201
    created = create_resp.json()
    assert created["status"] == "queued"
    assert created["source_format"] == "pdf"
    assert created["target_format"] == "txt"
    assert created["download_url"] is None

    # Mark job done in fake DB and verify GET returns signed download URL.
    job_id = created["id"]
    jobs.rows[job_id]["status"] = "done"
    jobs.rows[job_id]["output_path"] = "2026/11/27/abc/report.txt"

    get_resp = client.get(f"/jobs/{job_id}")
    assert get_resp.status_code == 200
    fetched = get_resp.json()
    assert fetched["status"] == "done"
    assert fetched["download_url"].startswith(
        "https://supabase.example/download/results/2026/11/27/abc/report.txt"
    )


def test_create_job_rejects_spoofed_magic_bytes(test_settings: Settings) -> None:
    """POST /jobs rejects a file whose magic bytes do not match its extension."""
    storage = FakeStorageService(header_bytes=b"%PDF-1.7\n...")
    client = _make_client(test_settings, storage, FakeJobService())

    response = client.post(
        "/jobs",
        json={
            "input_path": "2026/11/27/abc/fake.png",
            "original_filename": "fake.png",
            "size_bytes": 1024,
            "target_format": "jpg",
        },
    )
    assert response.status_code == 400
    assert "does not match" in response.json()["error"]["message"]


def test_get_job_returns_404_for_unknown_id(test_settings: Settings) -> None:
    """GET /jobs/{id} returns 404 when the job UUID does not exist."""
    client = _make_client(test_settings, FakeStorageService(), FakeJobService())
    response = client.get(f"/jobs/{uuid4()}")
    assert response.status_code == 404
