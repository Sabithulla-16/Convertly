"""Schemas for conversion/merge jobs."""

from datetime import datetime
from enum import Enum
from typing import Any
from uuid import UUID

from pydantic import BaseModel, Field, field_validator, model_validator


class JobStatus(str, Enum):
    """Lifecycle states for a conversion job."""

    QUEUED = "queued"
    PROCESSING = "processing"
    DONE = "done"
    FAILED = "failed"
    EXPIRED = "expired"


class JobOutputFile(BaseModel):
    """Metadata and signed download URL for one output file."""

    name: str
    size_bytes: int
    path: str | None = None
    download_url: str | None = None


class JobWarning(BaseModel):
    """Structured warning returned on a completed job."""

    code: str
    message: str


class JobErrorDetail(BaseModel):
    """Structured error code and message returned on a failed job."""

    code: str
    message: str


class JobCreateRequest(BaseModel):
    """Request body for POST /jobs.

    Accepts either `input_path` (single file, legacy) or `input_paths` (ordered
    list of 1..N files). When both are supplied, `input_paths` takes precedence.
    """

    input_path: str | None = Field(default=None, min_length=1, max_length=512)
    input_paths: list[str] | None = None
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

    @model_validator(mode="after")
    def ensure_at_least_one_input(self) -> "JobCreateRequest":
        cleaned_paths = [p.strip() for p in (self.input_paths or []) if str(p).strip()]
        if cleaned_paths:
            self.input_paths = cleaned_paths
            self.input_path = cleaned_paths[0]
            return self
        if self.input_path and self.input_path.strip():
            self.input_path = self.input_path.strip()
            self.input_paths = [self.input_path]
            return self
        raise ValueError("Either input_path or a non-empty input_paths list is required.")

    def resolved_input_paths(self) -> list[str]:
        """Return the ordered list of storage paths (including legacy extra_input_paths)."""
        base = list(self.input_paths or ([self.input_path] if self.input_path else []))
        extra = self.options.get("extra_input_paths")
        if isinstance(extra, list):
            for p in extra:
                s = str(p).strip()
                if s and s not in base:
                    base.append(s)
        return base


class JobResponse(BaseModel):
    """Public representation of a job returned by POST /jobs and GET /jobs/{id}."""

    id: UUID
    status: JobStatus
    input_path: str
    input_paths: list[str] = Field(default_factory=list)
    output_path: str | None = None
    outputs: list[JobOutputFile] = Field(default_factory=list)
    source_format: str
    target_format: str
    original_filename: str
    size_bytes: int
    original_size_bytes: int | None = None
    output_size_bytes: int | None = None
    output_filename: str | None = None
    error_message: str | None = None
    error: JobErrorDetail | None = None
    warnings: list[JobWarning] = Field(default_factory=list)
    created_at: datetime
    started_at: datetime | None = None
    finished_at: datetime | None = None
    expires_at: datetime
    attempts: int = 0
    max_attempts: int = 3
    download_url: str | None = None
    zip_url: str | None = None
