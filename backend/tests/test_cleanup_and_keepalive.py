"""Phase 9 tests for 24h CleanupService and /health/db keep-alive endpoint."""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from typing import Any

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.services.cleanup_service import CleanupService


class FakeQuery:
    """Minimal fluent mock for Supabase PostgREST table queries."""

    def __init__(self, table_rows: list[dict[str, Any]]) -> None:
        self._rows = table_rows
        self._mode = "select"
        self._update_data: dict[str, Any] = {}
        self._filters: list[Any] = []

    def select(self, *_args: str) -> FakeQuery:
        self._mode = "select"
        return self

    def update(self, data: dict[str, Any]) -> FakeQuery:
        self._mode = "update"
        self._update_data = data
        return self

    def neq(self, col: str, val: Any) -> FakeQuery:
        self._filters.append(lambda r: r.get(col) != val)
        return self

    def lte(self, col: str, val: Any) -> FakeQuery:
        self._filters.append(lambda r: (r.get(col) or "") <= val)
        return self

    def in_(self, col: str, vals: list[Any]) -> FakeQuery:
        val_set = set(vals)
        self._filters.append(lambda r: r.get(col) in val_set)
        return self

    def limit(self, _n: int) -> FakeQuery:
        return self

    def execute(self) -> SimpleNamespace:
        matched = [r for r in self._rows if all(fn(r) for fn in self._filters)]
        if self._mode == "update":
            for row in matched:
                row.update(self._update_data)
        return SimpleNamespace(data=matched)


class FakeBucket:
    """Minimal mock for Supabase Storage bucket operations."""

    def __init__(self, objects: list[dict[str, Any]]) -> None:
        self.objects = objects
        self.removed_paths: list[str] = []

    def list(self, prefix: str = "") -> list[dict[str, Any]]:
        if prefix:
            return []
        return list(self.objects)

    def remove(self, paths: list[str]) -> list[dict[str, Any]]:
        self.removed_paths.extend(paths)
        path_set = set(paths)
        self.objects = [o for o in self.objects if o["name"] not in path_set]
        return [{"name": p} for p in paths]


class FakeSupabaseClient:
    """Minimal mock Supabase client for CleanupService and /health/db."""

    def __init__(
        self,
        jobs: list[dict[str, Any]],
        uploads: list[dict[str, Any]],
        results: list[dict[str, Any]],
    ) -> None:
        self.jobs = jobs
        self.buckets = {
            "uploads": FakeBucket(uploads),
            "results": FakeBucket(results),
        }

        class _Storage:
            def __init__(self, buckets: dict[str, FakeBucket]) -> None:
                self._buckets = buckets

            def from_(self, name: str) -> FakeBucket:
                return self._buckets[name]

        self.storage = _Storage(self.buckets)

    def table(self, _name: str) -> FakeQuery:
        return FakeQuery(self.jobs)


@pytest.mark.anyio
async def test_cleanup_service_expires_jobs_and_purges_orphans() -> None:
    """CleanupService deletes expired job files, marks jobs expired, and removes orphans."""
    now = datetime.now(timezone.utc)
    old_iso = (now - timedelta(hours=30)).isoformat()
    fresh_iso = (now + timedelta(hours=10)).isoformat()

    jobs = [
        {
            "id": "job-expired",
            "status": "done",
            "input_path": "old_in.pdf",
            "output_path": "old_out.txt",
            "expires_at": old_iso,
        },
        {
            "id": "job-active",
            "status": "queued",
            "input_path": "active_in.pdf",
            "output_path": None,
            "expires_at": fresh_iso,
        },
    ]
    uploads = [
        {"id": "1", "name": "old_in.pdf", "created_at": old_iso},
        {"id": "2", "name": "active_in.pdf", "created_at": old_iso},
        {"id": "3", "name": "orphan_old.png", "created_at": old_iso},
    ]
    results = [
        {"id": "4", "name": "old_out.txt", "created_at": old_iso},
    ]

    fake_client = FakeSupabaseClient(jobs=jobs, uploads=uploads, results=results)
    service = CleanupService(
        client=fake_client,  # type: ignore[arg-type]
        uploads_bucket="uploads",
        results_bucket="results",
        ttl_hours=24,
    )
    report = await service.run_cleanup()

    assert report.expired_jobs_marked == 1
    assert report.upload_files_deleted == 1
    assert report.result_files_deleted == 1
    assert report.orphan_files_deleted == 1
    assert jobs[0]["status"] == "expired"
    assert jobs[1]["status"] == "queued"
    assert "old_in.pdf" in fake_client.buckets["uploads"].removed_paths
    assert "orphan_old.png" in fake_client.buckets["uploads"].removed_paths
    assert "active_in.pdf" not in fake_client.buckets["uploads"].removed_paths
    assert "old_out.txt" in fake_client.buckets["results"].removed_paths


def test_health_db_endpoint_unconfigured_and_connected(
    test_settings: Settings,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """GET /health/db handles unconfigured and connected Supabase states."""
    app = create_app(settings=test_settings)
    with TestClient(app) as client:
        resp_unconf = client.get("/health/db")
    assert resp_unconf.status_code == 200
    assert resp_unconf.json() == {"status": "ok", "database": "unconfigured"}

    fake_client = FakeSupabaseClient(jobs=[], uploads=[], results=[])
    monkeypatch.setattr("app.api.health.get_supabase_client", lambda _s: fake_client)
    with TestClient(app) as client:
        resp_conn = client.get("/health/db")
    assert resp_conn.status_code == 200
    assert resp_conn.json() == {"status": "ok", "database": "connected"}
