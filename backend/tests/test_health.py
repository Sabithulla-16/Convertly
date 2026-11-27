"""Phase 1 tests for health endpoint, CORS, request-ID logging, settings, and errors."""

from fastapi import APIRouter
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app


def test_health_check(client: TestClient) -> None:
    """GET /health returns 200 OK, expected config fields, and X-Request-ID."""
    response = client.get("/health", headers={"X-Request-ID": "req-test-123"})

    assert response.status_code == 200
    assert response.headers["X-Request-ID"] == "req-test-123"
    data = response.json()
    assert data["status"] == "ok"
    assert data["max_file_size_mb"] == 50
    assert data["file_ttl_hours"] == 24
    assert data["environment"] == "development"


def test_health_generates_request_id_when_missing(client: TestClient) -> None:
    """Middleware generates an X-Request-ID header if the caller omits it."""
    response = client.get("/health")

    assert response.status_code == 200
    assert response.headers.get("X-Request-ID")


def test_cors_allows_configured_origin(client: TestClient) -> None:
    """CORS preflight succeeds for an origin in CORS_ORIGINS."""
    response = client.options(
        "/health",
        headers={
            "Origin": "http://localhost:3000",
            "Access-Control-Request-Method": "GET",
        },
    )

    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "http://localhost:3000"


def test_http_exception_handler_format(client: TestClient) -> None:
    """Unknown routes return the standardized JSON error envelope."""
    response = client.get("/does-not-exist")

    assert response.status_code == 404
    body = response.json()
    assert body["error"]["code"] == "http_404"
    assert "request_id" in body["error"]


def test_unhandled_exception_handler_returns_500() -> None:
    """Unhandled exceptions return a safe 500 JSON response without leaking internals."""
    prod_settings = Settings(_env_file=None, debug=False)
    app = create_app(settings=prod_settings)
    boom_router = APIRouter()

    @boom_router.get("/boom")
    async def boom() -> None:
        raise RuntimeError("sensitive internal detail")

    app.include_router(boom_router)

    with TestClient(app, raise_server_exceptions=False) as test_client:
        response = test_client.get("/boom")

    assert response.status_code == 500
    body = response.json()
    assert body["error"]["code"] == "internal_server_error"
    assert "sensitive internal detail" not in response.text


def test_settings_csv_parsing_and_bytes_property() -> None:
    """Settings parses CSV strings for CORS/extensions and computes byte limits."""
    settings = Settings(
        _env_file=None,
        cors_origins="https://a.example, https://b.example",
        allowed_extensions=".PDF, .Png , docx",
        max_file_size_mb=25,
    )

    assert settings.cors_origins == ["https://a.example", "https://b.example"]
    assert settings.allowed_extensions == ["pdf", "png", "docx"]
    assert settings.max_file_size_bytes == 25 * 1024 * 1024
