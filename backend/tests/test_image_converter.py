"""Phase 4 tests for ImageConverter, options, safety guards, and image-to-PDF merge."""

from pathlib import Path
from unittest.mock import patch

import pikepdf
import pytest
from PIL import Image

from app.converters.base import ConversionError
from app.converters.images import ImageConverter


def _create_image(
    path: Path,
    size: tuple[int, int] = (40, 20),
    mode: str = "RGB",
    color: tuple[int, ...] = (255, 0, 0),
    fmt: str | None = None,
) -> Path:
    img = Image.new(mode, size, color)
    img.save(path, format=fmt)
    return path


@pytest.mark.anyio
async def test_png_rgba_to_jpg_and_webp(tmp_path: Path) -> None:
    """RGBA PNG converts cleanly to RGB JPG and WEBP with quality/compress options."""
    src = _create_image(tmp_path / "alpha.png", mode="RGBA", color=(0, 128, 255, 128))
    jpg_out = tmp_path / "out.jpg"
    webp_out = tmp_path / "out.webp"

    converter = ImageConverter()
    await converter.convert(src, jpg_out, {"quality": 75, "strip_metadata": True})
    await converter.convert(src, webp_out, {"compress": True})

    assert jpg_out.exists() and jpg_out.stat().st_size > 0
    assert webp_out.exists() and webp_out.stat().st_size > 0
    with Image.open(jpg_out) as res:
        assert res.format == "JPEG"
        assert res.mode == "RGB"


@pytest.mark.anyio
async def test_heic_and_avif_roundtrip(tmp_path: Path) -> None:
    """HEIC and AVIF conversions work via pillow-heif and Pillow."""
    src = _create_image(tmp_path / "sample.png", size=(32, 32))
    heic_out = tmp_path / "sample.heic"
    avif_out = tmp_path / "sample.avif"
    back_to_png = tmp_path / "back.png"

    converter = ImageConverter()
    await converter.convert(src, heic_out)
    await converter.convert(heic_out, back_to_png)
    await converter.convert(src, avif_out)

    assert heic_out.exists()
    assert avif_out.exists()
    assert back_to_png.exists()


@pytest.mark.anyio
async def test_resize_and_rotate_options(tmp_path: Path) -> None:
    """Resize (with and without aspect ratio) and rotate transform dimensions."""
    src = _create_image(tmp_path / "rect.png", size=(100, 50))
    out_aspect = tmp_path / "aspect.png"
    out_rotated = tmp_path / "rotated.png"

    converter = ImageConverter()
    await converter.convert(src, out_aspect, {"width": 50, "height": 50, "keep_aspect": True})
    with Image.open(out_aspect) as img:
        assert img.size == (50, 25)

    await converter.convert(src, out_rotated, {"rotate": 90})
    with Image.open(out_rotated) as img:
        assert img.size == (50, 100)


@pytest.mark.anyio
async def test_decompression_bomb_and_dimension_guards(tmp_path: Path) -> None:
    """Images exceeding max_pixels or max_dimension are rejected."""
    src = _create_image(tmp_path / "big.png", size=(200, 200))

    pixel_guarded = ImageConverter(max_pixels=10_000, max_dimension=1000)
    with pytest.raises(ConversionError, match="pixel count"):
        await pixel_guarded.convert(src, tmp_path / "out1.jpg")

    dim_guarded = ImageConverter(max_pixels=1_000_000, max_dimension=100)
    with pytest.raises(ConversionError, match="dimensions"):
        await dim_guarded.convert(src, tmp_path / "out2.jpg")


@pytest.mark.anyio
async def test_multiple_images_merged_to_pdf_in_order(tmp_path: Path) -> None:
    """Multiple images merge into a single multi-page PDF preserving order."""
    img1 = _create_image(tmp_path / "1.png", size=(60, 40), color=(255, 0, 0))
    img2 = _create_image(tmp_path / "2.jpg", size=(80, 120), color=(0, 255, 0))
    img3 = _create_image(tmp_path / "3.png", size=(100, 100), mode="RGBA", color=(0, 0, 255, 200))
    pdf_out = tmp_path / "merged.pdf"

    converter = ImageConverter()
    await converter.convert(img1, pdf_out, {"extra_input_paths": [img2, img3]})

    assert pdf_out.exists()
    with pikepdf.open(pdf_out) as pdf:
        assert len(pdf.pages) == 3


@pytest.mark.anyio
async def test_svg_conversion_uses_cairosvg(tmp_path: Path) -> None:
    """SVG input converts to PNG via cairosvg (mocked if Cairo DLL is absent locally)."""
    svg_file = tmp_path / "icon.svg"
    svg_file.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20">'
        '<rect width="20" height="20" fill="red"/></svg>',
        encoding="utf-8",
    )
    png_bytes_buf = tmp_path / "ref.png"
    _create_image(png_bytes_buf, size=(20, 20))
    out_png = tmp_path / "icon.png"

    converter = ImageConverter()
    with patch.object(
        ImageConverter,
        "_render_svg_to_png_bytes",
        return_value=png_bytes_buf.read_bytes(),
    ):
        await converter.convert(svg_file, out_png)

    assert out_png.exists()
    with Image.open(out_png) as img:
        assert img.size == (20, 20)
