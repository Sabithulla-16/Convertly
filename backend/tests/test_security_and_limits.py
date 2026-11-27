"""Phase 8 tests for ZIP-bomb protection, hashed-IP rate limiting, and optional auth."""

import zipfile
from pathlib import Path

import jwt
import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient

from app.api.deps import get_storage_service
from app.core.config import Settings
from app.core.limits import ZipBombError, validate_zip_safety
from app.core.security import limiter, verify_optional_auth
from app.main import create_app


def test_validate_zip_safety_rejects_traversal_and_ratio_bomb(tmp_path: Path) -> None:
    """ZIP safety check rejects path traversal and extreme compression ratios."""
    safe_zip = tmp_path / "safe.zip"
    with zipfile.ZipFile(safe_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("word/document.xml", "<doc>Hello</doc>")
    validate_zip_safety(safe_zip)

    traversal_zip = tmp_path / "traversal.zip"
    with zipfile.ZipFile(traversal_zip, "w") as zf:
        zf.writestr("../escape.txt", "evil")
    with pytest.raises(ZipBombError, match="traversal"):
        validate_zip_safety(traversal_zip)

    bomb_zip = tmp_path / "bomb.zip"
    with zipfile.ZipFile(bomb_zip, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("zeros.txt", "0" * 200_000)
    with pytest.raises(ZipBombError, match="compression ratio"):
        validate_zip_safety(bomb_zip, max_ratio=10.0)


@pytest.mark.anyio
async def test_verify_optional_auth_api_key_and_jwt() -> None:
    """Optional auth supports anonymous free tier, API keys, and HS256 JWTs."""
    free_settings = Settings(_env_file=None, require_auth=False, api_keys=["secret-key-1"])
    ctx_anon = await verify_optional_auth(settings=free_settings)
    assert ctx_anon.authenticated is False
    assert ctx_anon.tier == "free"

    ctx_key = await verify_optional_auth(settings=free_settings, x_api_key="secret-key-1")
    assert ctx_key.authenticated is True
    assert ctx_key.tier == "paid"

    with pytest.raises(HTTPException) as bad_key_exc:
        await verify_optional_auth(settings=free_settings, x_api_key="wrong")
    assert bad_key_exc.value.status_code == 401

    jwt_secret = "super-secret-jwt-key-for-tests-32b"
    jwt_settings = Settings(
        _env_file=None,
        require_auth=True,
        supabase_jwt_secret=jwt_secret,
    )
    token = jwt.encode({"sub": "user-42"}, jwt_secret, algorithm="HS256")
    ctx_jwt = await verify_optional_auth(
        settings=jwt_settings,
        authorization=f"Bearer {token}",
    )
    assert ctx_jwt.authenticated is True
    assert ctx_jwt.subject == "user-42"

    with pytest.raises(HTTPException) as missing_exc:
        await verify_optional_auth(settings=jwt_settings)
    assert missing_exc.value.status_code == 401


def test_rate_limiter_enforces_limit(
    test_settings: Settings,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Exceeding rate_limit_per_minute returns HTTP 429."""
    from tests.test_uploads_and_jobs import FakeStorageService

    limiter.reset()
    tight_settings = Settings(
        _env_file=None,
        rate_limit_per_minute="2/minute",
        rate_limit_per_day="100/day",
    )
    monkeypatch.setattr("app.api.uploads.get_settings", lambda: tight_settings)

    app = create_app(settings=tight_settings)
    app.dependency_overrides[get_storage_service] = lambda: FakeStorageService()

    with TestClient(app, raise_server_exceptions=False) as client:
        r1 = client.post("/uploads/sign", json={"filename": "a.pdf", "size_bytes": 100})
        r2 = client.post("/uploads/sign", json={"filename": "b.pdf", "size_bytes": 100})
        r3 = client.post("/uploads/sign", json={"filename": "c.pdf", "size_bytes": 100})

    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r3.status_code == 429
    limiter.reset()
