"""Supported conversion formats router."""

from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.converters.registry import ConverterRegistry
from app.core.config import Settings, get_settings
from app.core.operations import BEST_EFFORT_PAIRS, OPERATION_REGISTRY
from app.schemas.formats import FormatPair, FormatsResponse, FormatTypeLimits, OperationInfo

router = APIRouter(tags=["formats"])


def get_converter_registry(request: Request) -> ConverterRegistry:
    """Resolve the application's ConverterRegistry from app.state."""
    return request.app.state.converter_registry


@router.get("/formats", response_model=FormatsResponse, summary="List supported conversions")
async def list_formats(
    registry: Annotated[ConverterRegistry, Depends(get_converter_registry)],
    settings: Annotated[Settings, Depends(get_settings)],
) -> FormatsResponse:
    """Return all supported conversion pairs, per-type limits, and available operations."""
    raw_pairs = registry.list_pairs()
    pairs = [
        FormatPair(
            **item,
            best_effort=(item["source"], item["target"]) in BEST_EFFORT_PAIRS,
        )
        for item in raw_pairs
    ]
    limits = {
        "pdf": FormatTypeLimits(
            max_mb=settings.max_pdf_size_mb,
            max_pages=settings.max_pdf_pages,
            timeout_s=settings.pdf_timeout_seconds,
        ),
        "image": FormatTypeLimits(
            max_mb=settings.max_image_size_mb,
            timeout_s=settings.image_timeout_seconds,
        ),
        "office": FormatTypeLimits(
            max_mb=settings.max_office_size_mb,
            timeout_s=settings.libreoffice_timeout_seconds,
        ),
        "data": FormatTypeLimits(
            max_mb=settings.max_data_size_mb,
            timeout_s=settings.data_timeout_seconds,
        ),
        "text": FormatTypeLimits(
            max_mb=settings.max_text_size_mb,
            timeout_s=settings.pandoc_timeout_seconds,
        ),
    }
    operations = [
        OperationInfo(
            id=op.id,
            name=op.name,
            description=op.description,
            category=op.category,
            input_kind=op.input_kind,
            min_files=op.min_files,
            max_files=min(op.max_files, settings.max_files_per_job),
            accepted_extensions=list(op.accepted_extensions),
            source_format=op.source_format,
            target_format=op.target_format,
            output_kind=op.output_kind,
            options_schema=[dict(field) for field in op.options_schema],
        )
        for op in OPERATION_REGISTRY
        if registry.get_converter(op.source_format, op.target_format) is not None
    ]
    return FormatsResponse(
        total_pairs=len(pairs),
        pairs=pairs,
        by_source=registry.grouped_by_source(),
        limits=limits,
        operations=operations,
    )
