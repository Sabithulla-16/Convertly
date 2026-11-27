"""Rate limiting (hashed IPs), optional API-key/JWT auth, and ClamAV hook."""

import asyncio
import hmac
import logging
import socket
import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Annotated, Literal

import jwt
from fastapi import Depends, Header, HTTPException, Request, status
from slowapi import Limiter

from app.core.config import Settings, get_settings
from app.utils.file_validation import hash_client_ip

logger = logging.getLogger(__name__)


class MalwareDetectedError(RuntimeError):
    """Raised when the optional ClamAV scanner flags an uploaded file."""


@dataclass(slots=True)
class AuthContext:
    """Caller identity & tier resolved from optional API key or Supabase JWT."""

    authenticated: bool
    tier: Literal["free", "paid"]
    subject: str | None = None


def _extract_ip(request: Request) -> str:
    forwarded = request.headers.get("X-Forwarded-For")
    if forwarded:
        return forwarded.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"


def hashed_ip_key_func(request: Request) -> str:
    """Rate-limit key function that hashes client IPs so raw IPs are never stored."""
    settings = get_settings()
    return hash_client_ip(_extract_ip(request), settings.ip_hash_salt)


limiter = Limiter(key_func=hashed_ip_key_func)


async def verify_optional_auth(
    settings: Annotated[Settings, Depends(get_settings)],
    x_api_key: Annotated[str | None, Header()] = None,
    authorization: Annotated[str | None, Header()] = None,
) -> AuthContext:
    """Verify optional API key or Supabase Auth JWT for paid/authenticated tiers."""
    if x_api_key:
        for valid_key in settings.api_keys:
            if hmac.compare_digest(x_api_key, valid_key):
                return AuthContext(authenticated=True, tier="paid", subject="api_key")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid API key.",
        )

    if authorization and authorization.lower().startswith("bearer "):
        token = authorization.split(" ", 1)[1].strip()
        if not settings.supabase_jwt_secret:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="JWT verification is not configured on this server.",
            )
        try:
            claims = jwt.decode(
                token,
                settings.supabase_jwt_secret,
                algorithms=["HS256"],
                options={"verify_aud": False},
            )
            return AuthContext(
                authenticated=True,
                tier="paid",
                subject=str(claims.get("sub") or "jwt_user"),
            )
        except jwt.PyJWTError as exc:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=f"Invalid bearer token: {exc}",
            ) from exc

    if settings.require_auth:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        )

    return AuthContext(authenticated=False, tier="free", subject=None)


def _scan_clamd_sync(file_path: Path, host: str, port: int) -> None:
    """Stream a file to clamd INSTREAM without loading the whole file into RAM."""
    with socket.create_connection((host, port), timeout=15.0) as sock:
        sock.sendall(b"zINSTREAM\0")
        with file_path.open("rb") as fh:
            while True:
                chunk = fh.read(65536)
                if not chunk:
                    break
                sock.sendall(struct.pack("!I", len(chunk)) + chunk)
        sock.sendall(struct.pack("!I", 0))
        reply = sock.recv(4096).decode("utf-8", errors="replace").strip("\x00\r\n ")

    if "FOUND" in reply:
        raise MalwareDetectedError(f"Malware detected by ClamAV: {reply}")
    if "OK" not in reply:
        logger.warning("Unexpected ClamAV response: %s", reply)


async def scan_file_with_clamav(file_path: Path, settings: Settings) -> None:
    """Run ClamAV INSTREAM scan if ENABLE_CLAMAV=true; otherwise no-op."""
    if not settings.enable_clamav:
        return
    await asyncio.to_thread(
        _scan_clamd_sync,
        file_path,
        settings.clamav_host,
        settings.clamav_port,
    )
