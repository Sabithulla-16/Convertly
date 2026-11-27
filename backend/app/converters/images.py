"""Image conversion and multi-image-to-PDF merging via Pillow, pillow-heif, and img2pdf."""

import asyncio
import io
import warnings
from pathlib import Path
from typing import TYPE_CHECKING, Any

from app.converters.base import BaseConverter, ConversionError, ConversionResult

if TYPE_CHECKING:
    from PIL import Image

_HEIF_REGISTERED = False


def _ensure_heif_registered() -> None:
    global _HEIF_REGISTERED
    if not _HEIF_REGISTERED:
        from pillow_heif import register_heif_opener

        register_heif_opener()
        _HEIF_REGISTERED = True

RASTER_FORMATS: frozenset[str] = frozenset(
    {"jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "ico", "avif", "heic", "heif"}
)

_PILLOW_FORMAT_MAP: dict[str, str] = {
    "jpg": "JPEG",
    "jpeg": "JPEG",
    "png": "PNG",
    "webp": "WEBP",
    "gif": "GIF",
    "bmp": "BMP",
    "tiff": "TIFF",
    "ico": "ICO",
    "avif": "AVIF",
    "heic": "HEIF",
    "heif": "HEIF",
}

_RGB_ONLY_FORMATS: frozenset[str] = frozenset({"JPEG", "BMP"})
_QUALITY_FORMATS: frozenset[str] = frozenset({"JPEG", "WEBP", "AVIF", "HEIF"})


class ImageConverter(BaseConverter):
    """Converts between raster/HEIC/AVIF/SVG image formats and merges images to PDF."""

    name = "image_pillow"

    def __init__(
        self,
        *,
        max_pixels: int = 25_000_000,
        max_dimension: int = 10_000,
    ) -> None:
        self._max_pixels = max_pixels
        self._max_dimension = max_dimension

    def supported_pairs(self) -> set[tuple[str, str]]:
        pairs: set[tuple[str, str]] = set()
        for src in RASTER_FORMATS:
            for dst in RASTER_FORMATS:
                if src != dst:
                    pairs.add((src, dst))
            pairs.add((src, "pdf"))
        for dst in RASTER_FORMATS | {"pdf"}:
            pairs.add(("svg", dst))
        return pairs

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        opts = options or {}
        return await asyncio.to_thread(self._convert_sync, input_path, output_path, opts)

    def _convert_sync(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any],
    ) -> ConversionResult:
        from PIL import Image

        _ensure_heif_registered()
        src_ext = input_path.suffix.lower().lstrip(".")
        dst_ext = output_path.suffix.lower().lstrip(".")

        if dst_ext == "pdf":
            extra_paths = [Path(p) for p in options.get("extra_input_paths", [])]
            return self._images_to_pdf([input_path, *extra_paths], output_path, options)

        if src_ext == "svg":
            png_bytes = self._render_svg_to_png_bytes(input_path)
            with Image.open(io.BytesIO(png_bytes)) as img:
                return self._save_raster(img, output_path, dst_ext, options)

        return self._convert_raster(input_path, output_path, dst_ext, options)

    def _render_svg_to_png_bytes(self, input_path: Path) -> bytes:
        try:
            import cairosvg
        except (ImportError, OSError) as exc:
            raise ConversionError(
                f"SVG conversion requires Cairo native libraries: {exc}"
            ) from exc

        try:
            return cairosvg.svg2png(url=str(input_path))
        except Exception as exc:
            raise ConversionError(f"Failed to render SVG: {exc}") from exc

    def _render_svg_to_pdf(self, input_path: Path, output_path: Path) -> ConversionResult:
        try:
            import cairosvg
        except (ImportError, OSError) as exc:
            raise ConversionError(
                f"SVG to PDF conversion requires Cairo native libraries: {exc}"
            ) from exc

        try:
            cairosvg.svg2pdf(url=str(input_path), write_to=str(output_path))
            return ConversionResult(output_path=output_path)
        except Exception as exc:
            raise ConversionError(f"Failed to convert SVG to PDF: {exc}") from exc

    def _open_checked_image(self, path: Path) -> "Image.Image":
        from PIL import Image, UnidentifiedImageError

        Image.MAX_IMAGE_PIXELS = self._max_pixels
        try:
            with warnings.catch_warnings():
                warnings.simplefilter("error", Image.DecompressionBombWarning)
                img = Image.open(path)
                img.load()
        except (Image.DecompressionBombError, Image.DecompressionBombWarning) as exc:
            raise ConversionError(
                "Image rejected: exceeds maximum allowed pixel count (decompression bomb guard)."
            ) from exc
        except UnidentifiedImageError as exc:
            raise ConversionError(f"Unrecognized or corrupt image file: {path.name}") from exc

        if img.width > self._max_dimension or img.height > self._max_dimension:
            img.close()
            raise ConversionError(
                f"Image dimensions ({img.width}x{img.height}) exceed "
                f"maximum {self._max_dimension}px."
            )
        return img

    def _apply_transforms(self, img: "Image.Image", options: dict[str, Any]) -> "Image.Image":
        from PIL import Image, ImageOps

        img = ImageOps.exif_transpose(img)

        rotate = options.get("rotate")
        if rotate:
            img = img.rotate(-float(rotate), expand=True)

        width = options.get("width")
        height = options.get("height")
        keep_aspect = bool(options.get("keep_aspect", True))

        if width or height:
            target_w = int(width) if width else img.width
            target_h = int(height) if height else img.height
            if target_w <= 0 or target_h <= 0:
                raise ConversionError("Resize width and height must be positive integers.")
            if target_w > self._max_dimension or target_h > self._max_dimension:
                raise ConversionError(
                    f"Requested resize ({target_w}x{target_h}) exceeds "
                    f"maximum {self._max_dimension}px."
                )
            if keep_aspect:
                img.thumbnail((target_w, target_h), Image.Resampling.LANCZOS)
            else:
                img = img.resize((target_w, target_h), Image.Resampling.LANCZOS)

        return img

    def _convert_raster(
        self,
        input_path: Path,
        output_path: Path,
        dst_ext: str,
        options: dict[str, Any],
    ) -> ConversionResult:
        with self._open_checked_image(input_path) as img:
            return self._save_raster(img, output_path, dst_ext, options)

    def _save_raster(
        self,
        img: "Image.Image",
        output_path: Path,
        dst_ext: str,
        options: dict[str, Any],
    ) -> ConversionResult:
        from PIL import Image

        pil_format = _PILLOW_FORMAT_MAP.get(dst_ext)
        if not pil_format:
            raise ConversionError(f"Unsupported target image format: .{dst_ext}")

        transformed = self._apply_transforms(img, options)

        if pil_format in _RGB_ONLY_FORMATS and transformed.mode not in ("RGB", "L"):
            if transformed.mode in ("RGBA", "LA", "PA"):
                background = Image.new("RGB", transformed.size, (255, 255, 255))
                alpha = transformed.split()[-1]
                background.paste(transformed.convert("RGBA"), mask=alpha)
                transformed = background
            else:
                transformed = transformed.convert("RGB")

        save_kwargs: dict[str, Any] = {}
        compress = bool(options.get("compress", False))
        quality = options.get("quality")

        if pil_format in _QUALITY_FORMATS:
            resolved_quality = int(quality) if quality is not None else (70 if compress else 85)
            save_kwargs["quality"] = max(1, min(100, resolved_quality))
            save_kwargs["optimize"] = True
        elif pil_format == "PNG":
            save_kwargs["optimize"] = True
            save_kwargs["compress_level"] = 9 if compress else 6

        if not options.get("strip_metadata", False):
            exif = img.info.get("exif")
            if exif and pil_format in {"JPEG", "WEBP", "PNG", "TIFF"}:
                save_kwargs["exif"] = exif

        transformed.save(output_path, format=pil_format, **save_kwargs)
        return ConversionResult(output_path=output_path)

    def _images_to_pdf(
        self,
        input_paths: list[Path],
        output_path: Path,
        options: dict[str, Any],
    ) -> ConversionResult:
        import img2pdf
        from PIL import Image

        if len(input_paths) == 1 and input_paths[0].suffix.lower() == ".svg":
            return self._render_svg_to_pdf(input_paths[0], output_path)

        prepared_buffers: list[bytes] = []
        for path in input_paths:
            if path.suffix.lower() == ".svg":
                img_bytes = self._render_svg_to_png_bytes(path)
                with Image.open(io.BytesIO(img_bytes)) as img:
                    prepared_buffers.append(self._image_to_pdf_ready_bytes(img, options))
            else:
                with self._open_checked_image(path) as img:
                    prepared_buffers.append(self._image_to_pdf_ready_bytes(img, options))

        pdf_bytes = img2pdf.convert(prepared_buffers)
        output_path.write_bytes(pdf_bytes)
        return ConversionResult(output_path=output_path)

    def _image_to_pdf_ready_bytes(
        self,
        img: "Image.Image",
        options: dict[str, Any],
    ) -> bytes:
        from PIL import Image

        transformed = self._apply_transforms(img, options)
        if transformed.mode in ("RGBA", "LA", "PA"):
            background = Image.new("RGB", transformed.size, (255, 255, 255))
            alpha = transformed.split()[-1]
            background.paste(transformed.convert("RGBA"), mask=alpha)
            transformed = background
        elif transformed.mode not in ("RGB", "L"):
            transformed = transformed.convert("RGB")

        buf = io.BytesIO()
        transformed.save(buf, format="PNG", optimize=True)
        return buf.getvalue()
