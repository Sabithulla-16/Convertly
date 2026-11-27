"""Converter registry mapping (source_ext, target_ext) pairs to plugins."""

from collections import defaultdict

from app.converters.base import BaseConverter
from app.converters.data_formats import DataFormatsConverter
from app.converters.images import ImageConverter
from app.converters.office import OfficeConverter
from app.converters.pandoc_conv import PandocConverter
from app.converters.pdf_tools import PdfToolkitConverter
from app.core.config import Settings


class ConverterRegistry:
    """Central registry of format converters and supported conversion pairs."""

    def __init__(self) -> None:
        self._pairs: dict[tuple[str, str], BaseConverter] = {}

    def register(self, converter: BaseConverter) -> None:
        """Register all (source, target) pairs declared by a converter."""
        for src, dst in converter.supported_pairs():
            normalized = (src.lower().lstrip("."), dst.lower().lstrip("."))
            self._pairs[normalized] = converter

    def get_converter(self, src: str, dst: str) -> BaseConverter | None:
        """Return the converter registered for (src, dst), or None if unsupported."""
        normalized = (src.lower().lstrip("."), dst.lower().lstrip("."))
        return self._pairs.get(normalized)

    def list_pairs(self) -> list[dict[str, str]]:
        """Return sorted conversion pairs with their owning converter name."""
        return [
            {"source": src, "target": dst, "converter": conv.name}
            for (src, dst), conv in sorted(self._pairs.items())
        ]

    def grouped_by_source(self) -> dict[str, list[str]]:
        """Return a mapping of source extension -> sorted target extensions."""
        grouped: dict[str, list[str]] = defaultdict(list)
        for src, dst in sorted(self._pairs.keys()):
            grouped[src].append(dst)
        return dict(grouped)


def build_default_registry(settings: Settings | None = None) -> ConverterRegistry:
    """Construct the application ConverterRegistry respecting per-converter kill-switches."""
    registry = ConverterRegistry()
    if settings is not None:
        if settings.enable_image_converter:
            registry.register(
                ImageConverter(
                    max_pixels=settings.max_image_pixels,
                    max_dimension=settings.max_image_dimension,
                )
            )
        if settings.enable_pdf_toolkit:
            registry.register(
                PdfToolkitConverter(
                    enable_agpl=settings.enable_agpl_pdf_tools,
                    enable_pdf2docx=settings.enable_pdf2docx,
                    max_pages=settings.max_pdf_pages,
                    max_dpi=settings.max_pdf_dpi,
                )
            )
        registry.register(
            OfficeConverter(
                enable_libreoffice=settings.enable_libreoffice,
                libreoffice_path=settings.libreoffice_path,
                timeout_seconds=settings.libreoffice_timeout_seconds,
            )
        )
        registry.register(PandocConverter(enable_pandoc=settings.enable_pandoc))
        if settings.enable_data_converter:
            registry.register(DataFormatsConverter(max_rows=settings.max_data_rows))
    else:
        registry.register(ImageConverter())
        registry.register(PdfToolkitConverter())
        registry.register(OfficeConverter())
        registry.register(PandocConverter())
        registry.register(DataFormatsConverter())
    return registry
