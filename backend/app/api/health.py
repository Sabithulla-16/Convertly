"""Health, readiness, and lightweight metrics endpoints."""

import asyncio
import os
import shutil
import tempfile
from pathlib import Path
from typing import Annotated

import psutil
from fastapi import APIRouter, Depends, HTTPException, status

from app.core.config import Settings, get_settings
from app.core.limits import check_disk_space, check_memory_pressure
from app.core.metrics import metrics
from app.schemas.health import HealthResponse
from app.services.job_service import JobService
from app.services.supabase_client import SupabaseConfigError, get_supabase_client

router = APIRouter(tags=["health"])


@router.get("/health", response_model=HealthResponse, summary="Lightweight liveness check")
async def health_check(
    settings: Annotated[Settings, Depends(get_settings)],
) -> HealthResponse:
    """Return service liveness without making any external network/DB calls."""
    return HealthResponse(
        status="ok",
        app_name=settings.app_name,
        version=settings.app_version,
        environment=settings.environment,
        max_file_size_mb=settings.max_file_size_mb,
        file_ttl_hours=settings.file_ttl_hours,
    )


@router.get("/ready", summary="Readiness check (DB, memory, disk)")
async def readiness_check(
    settings: Annotated[Settings, Depends(get_settings)],
) -> dict[str, object]:
    """Verify memory, ephemeral disk, and Supabase DB connectivity."""
    check_memory_pressure(settings)
    check_disk_space(settings)

    db_status = "unconfigured"
    try:
        client = get_supabase_client(settings)
        await asyncio.wait_for(
            asyncio.to_thread(lambda: client.table("jobs").select("id").limit(1).execute()),
            timeout=settings.supabase_timeout_seconds,
        )
        db_status = "connected"
    except SupabaseConfigError:
        db_status = "unconfigured"
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=f"Database readiness check failed: {exc}",
            headers={"Retry-After": str(settings.admission_retry_after_seconds)},
        ) from exc

    return {"status": "ready", "database": db_status}


@router.get("/health/db", summary="Database keep-alive and connectivity check")
async def health_db(
    settings: Annotated[Settings, Depends(get_settings)],
) -> dict[str, str]:
    """Run a lightweight query against public.jobs to verify DB connectivity."""
    try:
        client = get_supabase_client(settings)
    except SupabaseConfigError:
        return {"status": "ok", "database": "unconfigured"}

    await asyncio.to_thread(
        lambda: client.table("jobs").select("id").limit(1).execute()
    )
    return {"status": "ok", "database": "connected"}


@router.get("/metrics", summary="Basic in-process job metrics")
async def get_metrics() -> dict[str, object]:
    """Return job counts by status and conversion duration statistics."""
    return metrics.snapshot()


@router.get("/metrics-lite", summary="Lightweight memory, queue depth, and job metrics")
async def get_metrics_lite(
    settings: Annotated[Settings, Depends(get_settings)],
) -> dict[str, object]:
    """Return process RSS, system memory/disk, queue depth, and job status counts."""
    proc = psutil.Process(os.getpid())
    rss_mb = proc.memory_info().rss / (1024 * 1024)
    sys_mem = psutil.virtual_memory()
    disk = shutil.disk_usage(Path(tempfile.gettempdir()))

    queue_depth: int | None = None
    try:
        client = get_supabase_client(settings)
        queue_depth = await JobService(client).count_queued_jobs()
    except Exception:
        queue_depth = None

    snap = metrics.snapshot()
    return {
        "process_rss_mb": round(rss_mb, 2),
        "system_memory_percent": round(sys_mem.percent, 1),
        "free_memory_mb": round(sys_mem.available / (1024 * 1024), 1),
        "free_disk_mb": round(disk.free / (1024 * 1024), 1),
        "queue_depth": queue_depth,
        "jobs_by_status": snap["jobs_by_status"],
        "avg_duration_ms": snap["avg_duration_ms"],
    }
