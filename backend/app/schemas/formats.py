"""Schemas for supported conversion formats."""

from pydantic import BaseModel


class FormatPair(BaseModel):
    """A single supported (source -> target) conversion pair."""

    source: str
    target: str
    converter: str


class FormatsResponse(BaseModel):
    """Response returned by GET /formats for frontend and SEO pages."""

    total_pairs: int
    pairs: list[FormatPair]
    by_source: dict[str, list[str]]
