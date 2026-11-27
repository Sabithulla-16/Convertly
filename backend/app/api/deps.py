"""FastAPI dependencies for services and client metadata."""

from typing import Annotated

from fastapi import Depends, HTTPException, Request, status

from app.core.config import Settings, get_settings
from app.services.job_service import JobService
from app.services.storage_service import StorageService
from app.services.supabase_client import SupabaseConfigError, get_supabase_client
from supabase import Client


def get_supabase(
    settings: Annotated[Settings, Depends(get_settings)],
) -> Client:
    """Resolve the server-side Supabase client or return HTTP 503 if unconfigured."""
    try:
        return get_supabase_client(settings)
    except SupabaseConfigError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc


def get_storage_service(
    client: Annotated[Client, Depends(get_supabase)],
    settings: Annotated[Settings, Depends(get_settings)],
) -> StorageService:
    """Provide a StorageService bound to the configured private buckets."""
    return StorageService(
        client=client,
        uploads_bucket=settings.supabase_uploads_bucket,
        results_bucket=settings.supabase_results_bucket,
    )


def get_job_service(
    client: Annotated[Client, Depends(get_supabase)],
) -> JobService:
    """Provide a JobService backed by Supabase Postgres."""
    return JobService(client=client)


def get_client_ip(request: Request) -> str:
    """Extract the best-effort client IP from X-Forwarded-For or socket peer."""
    forwarded = request.headers.get("X-Forwarded-For")
    if forwarded:
        return forwarded.split(",")[0].strip()
    if request.client and request.client.host:
        return request.client.host
    return "unknown"
