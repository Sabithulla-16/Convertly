"""Conversion job creation and status router."""

from typing import Annotated, Any
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Request, status

from app.api.deps import get_client_ip, get_job_service, get_storage_service
from app.core.config import Settings, get_settings
from app.core.limits import check_disk_space, check_memory_pressure, check_queue_capacity
from app.core.operations import (
    ErrorCode,
    OptionValidationError,
    map_exception_to_error_code,
    validate_job_options,
)
from app.core.secrets import split_secret_options
from app.core.security import AuthContext, limiter, verify_optional_auth
from app.schemas.jobs import (
    JobCreateRequest,
    JobErrorDetail,
    JobOutputFile,
    JobResponse,
    JobStatus,
    JobWarning,
)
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


async def _build_job_response(
    row: dict[str, Any],
    settings: Settings,
    storage: StorageService,
    *,
    sign_urls: bool = True,
) -> JobResponse:
    """Map a Postgres job row into a backward-compatible JobResponse."""
    raw_outputs = row.get("outputs") if isinstance(row.get("outputs"), list) else []
    outputs: list[JobOutputFile] = []
    download_url: str | None = None
    zip_url: str | None = None

    is_done = row.get("status") == JobStatus.DONE.value
    if is_done and sign_urls:
        if raw_outputs:
            for item in raw_outputs:
                if not isinstance(item, dict):
                    continue
                obj_path = item.get("path")
                signed = None
                if obj_path:
                    signed = await storage.create_signed_download_url(
                        bucket=settings.supabase_results_bucket,
                        object_path=str(obj_path),
                        expires_in_seconds=settings.signed_url_ttl_seconds,
                    )
                outputs.append(
                    JobOutputFile(
                        name=str(item.get("name", "output")),
                        size_bytes=int(item.get("size_bytes", 0)),
                        path=str(obj_path) if obj_path else None,
                        download_url=signed,
                    )
                )
        if row.get("output_path"):
            download_url = await storage.create_signed_download_url(
                bucket=settings.supabase_results_bucket,
                object_path=str(row["output_path"]),
                expires_in_seconds=settings.signed_url_ttl_seconds,
            )
            if str(row["output_path"]).lower().endswith(".zip"):
                zip_url = download_url

    raw_warnings = row.get("warnings") if isinstance(row.get("warnings"), list) else []
    warnings: list[JobWarning] = []
    for w in raw_warnings:
        if isinstance(w, dict) and "message" in w:
            warnings.append(
                JobWarning(code=str(w.get("code", "best_effort")), message=str(w["message"]))
            )
        elif isinstance(w, str):
            warnings.append(JobWarning(code="best_effort", message=w))

    error_detail: JobErrorDetail | None = None
    if row.get("status") == JobStatus.FAILED.value and row.get("error_message"):
        code = row.get("error_code")
        msg = str(row["error_message"])
        if not code:
            code, msg = map_exception_to_error_code(msg)
        error_detail = JobErrorDetail(code=str(code), message=msg)

    raw_inputs = row.get("input_paths")
    input_paths = (
        [str(p) for p in raw_inputs]
        if isinstance(raw_inputs, list) and raw_inputs
        else [str(row["input_path"])]
    )

    data = dict(row)
    data.pop("outputs", None)
    data.pop("warnings", None)
    data.pop("input_paths", None)
    data.pop("options", None)
    data.pop("error_code", None)

    return JobResponse(
        **data,
        input_paths=input_paths,
        outputs=outputs,
        warnings=warnings,
        error=error_detail,
        download_url=download_url,
        zip_url=zip_url,
    )


@router.post(
    "",
    response_model=JobResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create a conversion job from uploaded file(s)",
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
    """Validate uploaded file(s), operation options, and enqueue a conversion job."""
    check_memory_pressure(settings)
    check_disk_space(settings)
    queued_count = await jobs.count_queued_jobs()
    check_queue_capacity(queued_count, settings)

    raw_paths = body.resolved_input_paths()
    validated_paths = [_validate_object_path(p) for p in raw_paths]

    if len(validated_paths) > settings.max_files_per_job:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={
                "code": ErrorCode.TOO_MANY_FILES,
                "message": f"At most {settings.max_files_per_job} files are allowed per job.",
                "field": "input_paths",
            },
        )

    max_total_bytes = settings.max_total_mb_per_job * 1024 * 1024
    if len(validated_paths) > 1 and body.size_bytes > max_total_bytes:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={
                "code": ErrorCode.TOTAL_SIZE_EXCEEDED,
                "message": (
                    f"Total size exceeds the {settings.max_total_mb_per_job} MB per-job limit."
                ),
                "field": "size_bytes",
            },
        )

    try:
        safe_name, source_format = validate_upload_metadata(
            filename=body.original_filename,
            size_bytes=body.size_bytes if len(validated_paths) == 1 else 1,
            settings=settings,
        )
    except FileValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    if body.target_format not in settings.allowed_extensions and body.target_format != "zip":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Unsupported target format: .{body.target_format}",
        )

    try:
        normalized_options = validate_job_options(
            source_format=source_format,
            target_format=body.target_format,
            options=body.options,
            settings=settings,
        )
    except OptionValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail={
                "code": exc.code,
                "message": exc.message,
                "field": exc.field,
            },
        ) from exc

    primary_path = validated_paths[0]
    try:
        header_bytes = await storage.read_upload_header(primary_path)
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

    persisted_options, secret_options = split_secret_options(normalized_options)
    persisted_options.pop("extra_input_paths", None)
    if secret_options:
        persisted_options["_needs_ephemeral_input"] = True

    ip_hash = hash_client_ip(client_ip, settings.ip_hash_salt)
    row = await jobs.create_job(
        input_path=primary_path,
        input_paths=validated_paths,
        options=persisted_options,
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
        job_uuid = UUID(str(row["id"]))
        if secret_options:
            job_queue.set_job_secrets(job_uuid, secret_options)
        job_queue.notify_new_job()

    return await _build_job_response(row, settings, storage, sign_urls=False)


@router.get(
    "/{job_id}",
    response_model=JobResponse,
    summary="Get job status and signed download URL(s)",
)
async def get_job(
    job_id: UUID,
    settings: Annotated[Settings, Depends(get_settings)],
    storage: Annotated[StorageService, Depends(get_storage_service)],
    jobs: Annotated[JobService, Depends(get_job_service)],
) -> JobResponse:
    """Return job status and, when done, signed download URL(s) for the result(s)."""
    try:
        row = await jobs.get_job(job_id)
    except JobNotFoundError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc

    return await _build_job_response(row, settings, storage, sign_urls=True)
