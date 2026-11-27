"""Supported conversion formats router."""

from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.converters.registry import ConverterRegistry
from app.schemas.formats import FormatPair, FormatsResponse

router = APIRouter(tags=["formats"])


def get_converter_registry(request: Request) -> ConverterRegistry:
    """Resolve the application's ConverterRegistry from app.state."""
    return request.app.state.converter_registry


@router.get("/formats", response_model=FormatsResponse, summary="List supported conversions")
async def list_formats(
    registry: Annotated[ConverterRegistry, Depends(get_converter_registry)],
) -> FormatsResponse:
    """Return all supported (source, target) conversion pairs."""
    raw_pairs = registry.list_pairs()
    return FormatsResponse(
        total_pairs=len(raw_pairs),
        pairs=[FormatPair(**item) for item in raw_pairs],
        by_source=registry.grouped_by_source(),
    )
