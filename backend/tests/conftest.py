"""Shared pytest fixtures for backend tests."""

from collections.abc import Generator

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app


@pytest.fixture()
def test_settings() -> Settings:
    """Provide deterministic test settings without reading a local .env file."""
    return Settings(
        _env_file=None,
        environment="development",
        debug=True,
        cors_origins=["http://localhost:3000"],
        max_file_size_mb=50,
        file_ttl_hours=24,
        supabase_url="",
        supabase_service_role_key="",
    )


@pytest.fixture()
def client(test_settings: Settings) -> Generator[TestClient, None, None]:
    """Provide a FastAPI TestClient configured with test_settings."""
    app = create_app(settings=test_settings)
    with TestClient(app, raise_server_exceptions=False) as test_client:
        yield test_client
