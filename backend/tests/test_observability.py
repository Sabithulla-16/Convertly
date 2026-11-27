"""Phase 10 tests for metrics endpoint and optional Sentry initialization."""

from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.core.metrics import metrics
from app.main import create_app


def test_metrics_endpoint_reports_counts_and_durations(client: TestClient) -> None:
    """GET /metrics returns job status counts and duration stats."""
    metrics.increment_status("done")
    metrics.record_duration(0.25)

    resp = client.get("/metrics")
    assert resp.status_code == 200
    body = resp.json()
    assert body["jobs_by_status"]["done"] >= 1
    assert body["completed_samples"] >= 1
    assert body["max_duration_ms"] >= 250.0


def test_sentry_initializes_only_when_dsn_is_set() -> None:
    """Sentry SDK init is skipped when SENTRY_DSN is empty and called when set."""
    with patch("sentry_sdk.init") as mock_init:
        create_app(settings=Settings(_env_file=None, sentry_dsn=""))
        mock_init.assert_not_called()

        create_app(
            settings=Settings(
                _env_file=None,
                sentry_dsn="https://public@sentry.example.com/1",
            )
        )
        mock_init.assert_called_once()
