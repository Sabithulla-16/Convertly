"""Schemas for signed direct-to-storage upload requests."""

from pydantic import BaseModel, Field


class SignUploadRequest(BaseModel):
    """Request body for POST /uploads/sign."""

    filename: str = Field(..., min_length=1, max_length=255)
    size_bytes: int = Field(..., gt=0)


class SignUploadResponse(BaseModel):
    """Signed upload URL details returned to the browser client."""

    upload_url: str
    token: str | None = None
    object_path: str
    bucket: str
    sanitized_filename: str
    source_format: str
    expires_in_seconds: int
