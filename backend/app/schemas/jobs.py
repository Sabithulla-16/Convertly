"""Schemas for conversion/merge jobs."""

from datetime import datetime
from enum import Enum
from typing import Any
from uuid import UUID

from pydantic import BaseModel, Field, field_validator


class JobStatus(str, Enum):
    """Lifecycle states for a conversion job."""

    QUEUED = "queued"
    PROCESSING = "processing"
    DONE = "done"
    FAILED = "failed"
    EXPIRED = "expired"


class JobCreateRequest(BaseModel):
    """Request body for POST /jobs."""

    input_path: str = Field(..., min_length=1, max_length=512)
    original_filename: str = Field(..., min_length=1, max_length=255)
    size_bytes: int = Field(..., gt=0)
    target_format: str = Field(..., min_length=1, max_length=16)
    options: dict[str, Any] = Field(default_factory=dict)

    @field_validator("target_format")
    @classmethod
    def normalize_target_format(cls, value: str) -> str:
        """Normalize target format to lowercase without a leading dot."""
        cleaned = value.strip().lower().lstrip(".")
        if not cleaned:
            raise ValueError("target_format must not be empty.")
        return cleaned


class JobResponse(BaseModel):
    """Public representation of a job returned by POST /jobs and GET /jobs/{id}."""

    id: UUID
    status: JobStatus
    input_path: str
    output_path: str | None = None
    source_format: str
    target_format: str
    original_filename: str
    size_bytes: int
    error_message: str | None = None
    created_at: datetime
    started_at: datetime | None = None
    finished_at: datetime | None = None
    expires_at: datetime
    attempts: int = 0
    max_attempts: int = 3
    download_url: str | None = None
