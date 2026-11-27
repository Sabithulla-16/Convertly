"""Conversion job creation and status router."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, status

from app.api.deps import get_client_ip, get_job_service, get_storage_service
from app.core.config import Settings, get_settings
from app.core.limits import check_disk_space, check_memory_pressure, check_queue_capacity
from app.core.security import AuthContext, limiter, verify_optional_auth
from app.schemas.jobs import JobCreateRequest, JobResponse, JobStatus
from app.services.job_service import JobNotFoundError, JobService
from app.services.storage_service import StorageError, StorageService
from app.utils.file_validation import (
    FileValidationError,
    hash_client_ip,
    validate_upload_metadata,
)
from app.utils.mime_detection import MimeValidationError, validate_magic_bytes
from app.workers.queue import JobQueue

router = APIRouter(prefix="/jobs", tags=["jobs"])


def _validate_object_path(object_path: str) -> str:
    """Reject empty paths, leading slashes, or directory traversal segments."""
    cleaned = object_path.strip()
    if not cleaned or cleaned.startswith("/") or ".." in cleaned.split("/"):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Invalid input_path.",
        )
    return cleaned


@router.post(
    "",
    response_model=JobResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create a conversion job from an uploaded file",
)
@limiter.limit(lambda: get_settings().rate_limit_per_minute)
@limiter.limit(lambda: get_settings().rate_limit_per_day)
async def create_job(
    request: Request,
    body: JobCreateRequest,
    settings: Annotated[Settings, Depends(get_settings)],
    storage: Annotated[StorageService, Depends(get_storage_service)],
    jobs: Annotated[JobService, Depends(get_job_service)],
    client_ip: Annotated[str, Depends(get_client_ip)],
    _auth: Annotated[AuthContext, Depends(verify_optional_auth)],
) -> JobResponse:
    """Validate uploaded file magic bytes and enqueue a conversion job."""
    check_memory_pressure(settings)
    check_disk_space(settings)
    queued_count = await jobs.count_queued_jobs()
    check_queue_capacity(queued_count, settings)
    input_path = _validate_object_path(body.input_path)

    try:
        safe_name, source_format = validate_upload_metadata(
            filename=body.original_filename,
            size_bytes=body.size_bytes,
            settings=settings,
        )
    except FileValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    if body.target_format not in settings.allowed_extensions:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported target format: .{body.target_format}",
        )

    try:
        header_bytes = await storage.read_upload_header(input_path)
    except StorageError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    try:
        validate_magic_bytes(header_bytes, source_format)
    except MimeValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    ip_hash = hash_client_ip(client_ip, settings.ip_hash_salt)
    row = await jobs.create_job(
        input_path=input_path,
        source_format=source_format,
        target_format=body.target_format,
        original_filename=safe_name,
        size_bytes=body.size_bytes,
        client_ip_hash=ip_hash,
        ttl_hours=settings.file_ttl_hours,
        max_attempts=settings.job_max_attempts,
    )
    job_queue: JobQueue | None = getattr(request.app.state, "job_queue", None)
    if job_queue is not None:
        raw_extra = body.options.get("extra_input_paths")
        if isinstance(raw_extra, list):
            validated_extra = [_validate_object_path(str(p)) for p in raw_extra]
            body.options["extra_input_paths"] = validated_extra
        job_queue.set_job_options(UUID(str(row["id"])), body.options)
        job_queue.notify_new_job()
    return JobResponse(**row)


@router.get(
    "/{job_id}",
    response_model=JobResponse,
    summary="Get job status and signed download URL",
)
async def get_job(
    job_id: UUID,
    settings: Annotated[Settings, Depends(get_settings)],
    storage: Annotated[StorageService, Depends(get_storage_service)],
    jobs: Annotated[JobService, Depends(get_job_service)],
) -> JobResponse:
    """Return job status and, when done, a signed download URL for the result."""
    try:
        row = await jobs.get_job(job_id)
    except JobNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc

    download_url: str | None = None
    if row.get("status") == JobStatus.DONE.value and row.get("output_path"):
        download_url = await storage.create_signed_download_url(
            bucket=settings.supabase_results_bucket,
            object_path=row["output_path"],
            expires_in_seconds=settings.signed_url_ttl_seconds,
        )

    return JobResponse(**row, download_url=download_url)
