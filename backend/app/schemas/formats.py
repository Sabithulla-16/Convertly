"""Schemas for supported conversion formats and operations."""

from typing import Any, Literal

from pydantic import BaseModel, Field


class FormatPair(BaseModel):
    """A single supported (source -> target) conversion pair."""

    source: str
    target: str
    converter: str
    best_effort: bool = False


class FormatTypeLimits(BaseModel):
    """Per-category size, page, and timeout limits."""

    max_mb: int
    max_pages: int | None = None
    timeout_s: int


class OperationInfo(BaseModel):
    """Metadata and options schema for a non-pair or options-driven operation."""

    id: str
    name: str
    description: str
    category: str
    input_kind: Literal["single", "multiple"]
    min_files: int
    max_files: int
    accepted_extensions: list[str]
    source_format: str
    target_format: str
    output_kind: Literal["single", "multiple", "zip"]
    options_schema: list[dict[str, Any]] = Field(default_factory=list)


class FormatsResponse(BaseModel):
    """Response returned by GET /formats for frontend, mobile, and SEO pages."""

    total_pairs: int
    pairs: list[FormatPair]
    by_source: dict[str, list[str]]
    limits: dict[str, FormatTypeLimits] = Field(default_factory=dict)
    operations: list[OperationInfo] = Field(default_factory=list)
