"""Signed upload URL router."""

from datetime import datetime, timezone
from typing import Annotated
from uuid import uuid4

from fastapi import APIRouter, Depends, HTTPException, Request, status

from app.api.deps import get_storage_service
from app.core.config import Settings, get_settings
from app.core.limits import check_disk_space, check_memory_pressure
from app.core.security import AuthContext, limiter, verify_optional_auth
from app.schemas.uploads import SignUploadRequest, SignUploadResponse
from app.services.storage_service import StorageError, StorageService
from app.utils.file_validation import FileValidationError, validate_upload_metadata

router = APIRouter(prefix="/uploads", tags=["uploads"])


@router.post(
    "/sign",
    response_model=SignUploadResponse,
    summary="Create a signed direct-upload URL",
)
@limiter.limit(lambda: get_settings().rate_limit_per_minute)
@limiter.limit(lambda: get_settings().rate_limit_per_day)
async def sign_upload(
    request: Request,
    body: SignUploadRequest,
    settings: Annotated[Settings, Depends(get_settings)],
    storage: Annotated[StorageService, Depends(get_storage_service)],
    _auth: Annotated[AuthContext, Depends(verify_optional_auth)],
) -> SignUploadResponse:
    """Validate upload metadata and return a one-time Supabase signed upload URL."""
    check_memory_pressure(settings)
    check_disk_space(settings)
    try:
        safe_name, ext = validate_upload_metadata(
            filename=body.filename,
            size_bytes=body.size_bytes,
            settings=settings,
        )
    except FileValidationError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    date_prefix = datetime.now(timezone.utc).strftime("%Y/%m/%d")
    object_path = f"{date_prefix}/{uuid4().hex}/{safe_name}"

    try:
        signed = await storage.create_signed_upload_url(object_path)
    except StorageError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=str(exc),
        ) from exc

    return SignUploadResponse(
        upload_url=signed["signed_url"],
        token=signed.get("token"),
        object_path=object_path,
        bucket=settings.supabase_uploads_bucket,
        sanitized_filename=safe_name,
        source_format=ext,
        expires_in_seconds=settings.signed_url_ttl_seconds,
    )
