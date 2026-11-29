"""End-to-end converter coverage audit for Convertly backend.

Builds tiny valid fixture files in a temporary directory, executes every
registered pair, PDF/image operation, and image option through the real
converter classes, verifies output magic bytes / parseability, records
wall-clock time and peak Python memory (tracemalloc), and writes
`docs/capability-matrix.md`.
"""

from __future__ import annotations

import asyncio
import json
import shutil
import sys
import tempfile
import time
import tracemalloc
import zipfile
from dataclasses import dataclass
from pathlib import Path
from typing import Any

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.converters.office import _LIBREOFFICE_PAIRS  # noqa: E402
from app.converters.pandoc_conv import _PANDOC_FORMAT_MAP  # noqa: E402
from app.converters.registry import build_default_registry  # noqa: E402
from app.core.config import get_settings  # noqa: E402


@dataclass
class AuditRow:
    item: str
    status: str
    converter: str
    time_ms: float
    peak_mb: float
    notes: str


def _build_minimal_pdf(pages: int = 1) -> bytes:
    """Build a minimal valid 1- or 2-page PDF with extractable text."""
    import pikepdf

    pdf = pikepdf.Pdf.new()
    for idx in range(pages):
        page = pdf.add_blank_page(page_size=(200, 200))
        content = f"BT /F1 12 Tf 20 150 Td (Convertly Page {idx + 1}) Tj ET".encode("ascii")
        page.Contents = pdf.make_stream(content)
        page.Resources = pikepdf.Dictionary(
            Font=pikepdf.Dictionary(
                F1=pikepdf.Dictionary(
                    Type=pikepdf.Name.Font,
                    Subtype=pikepdf.Name.Type1,
                    BaseFont=pikepdf.Name.Helvetica,
                )
            )
        )
    from io import BytesIO

    buf = BytesIO()
    pdf.save(buf)
    return buf.getvalue()


def _create_fixtures(tmp: Path) -> dict[str, Path]:
    from PIL import Image
    from pillow_heif import register_heif_opener

    register_heif_opener()
    fixtures: dict[str, Path] = {}

    img = Image.new("RGBA", (24, 24), (16, 185, 129, 255))
    rgb = img.convert("RGB")
    for ext, fmt, src in [
        ("png", "PNG", img),
        ("jpg", "JPEG", rgb),
        ("jpeg", "JPEG", rgb),
        ("webp", "WEBP", img),
        ("gif", "GIF", img),
        ("bmp", "BMP", rgb),
        ("tiff", "TIFF", img),
        ("ico", "ICO", img),
        ("avif", "AVIF", img),
        ("heic", "HEIF", img),
        ("heif", "HEIF", img),
    ]:
        p = tmp / f"sample.{ext}"
        src.save(p, format=fmt)
        fixtures[ext] = p

    svg = tmp / "sample.svg"
    svg.write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24">'
        '<rect width="24" height="24" fill="#10B981"/></svg>',
        encoding="utf-8",
    )
    fixtures["svg"] = svg

    pdf1 = tmp / "sample.pdf"
    pdf1.write_bytes(_build_minimal_pdf(1))
    fixtures["pdf"] = pdf1

    pdf2 = tmp / "sample2.pdf"
    pdf2.write_bytes(_build_minimal_pdf(2))
    fixtures["pdf2"] = pdf2

    # Protected PDF for unlock test
    import pikepdf

    pdf_prot = tmp / "protected.pdf"
    with pikepdf.open(pdf1) as p:
        p.save(pdf_prot, encryption=pikepdf.Encryption(owner="secret", user="secret", R=6))
    fixtures["pdf_protected"] = pdf_prot

    # Data & text fixtures
    (tmp / "sample.csv").write_text("name,score\nalice,10\nbob,20\n", encoding="utf-8")
    fixtures["csv"] = tmp / "sample.csv"

    (tmp / "sample.json").write_text('[{"name":"alice","score":10}]', encoding="utf-8")
    fixtures["json"] = tmp / "sample.json"

    (tmp / "sample.xml").write_text(
        "<root><item><name>alice</name><score>10</score></item></root>",
        encoding="utf-8",
    )
    fixtures["xml"] = tmp / "sample.xml"

    (tmp / "sample.yaml").write_text("- name: alice\n  score: 10\n", encoding="utf-8")
    fixtures["yaml"] = tmp / "sample.yaml"
    (tmp / "sample.yml").write_text("- name: alice\n  score: 10\n", encoding="utf-8")
    fixtures["yml"] = tmp / "sample.yml"

    (tmp / "sample.txt").write_text("Hello Convertly\nLine 2\n", encoding="utf-8")
    fixtures["txt"] = tmp / "sample.txt"

    (tmp / "sample.md").write_text("# Hello\n\nConvertly **test**.\n", encoding="utf-8")
    fixtures["md"] = tmp / "sample.md"

    (tmp / "sample.html").write_text(
        "<!doctype html><html><body><h1>Hello</h1></body></html>",
        encoding="utf-8",
    )
    fixtures["html"] = tmp / "sample.html"

    (tmp / "sample.rtf").write_text(
        r"{\rtf1\ansi Hello Convertly}",
        encoding="utf-8",
    )
    fixtures["rtf"] = tmp / "sample.rtf"

    import docx
    import openpyxl
    from pptx import Presentation

    d = docx.Document()
    d.add_paragraph("Hello Convertly DOCX")
    d.save(tmp / "sample.docx")
    fixtures["docx"] = tmp / "sample.docx"

    wb = openpyxl.Workbook()
    ws = wb.active
    ws.append(["name", "score"])
    ws.append(["alice", 10])
    wb.save(tmp / "sample.xlsx")
    fixtures["xlsx"] = tmp / "sample.xlsx"

    prs = Presentation()
    slide = prs.slides.add_slide(prs.slide_layouts[1])
    slide.shapes.title.text = "Hello Convertly"
    prs.save(tmp / "sample.pptx")
    fixtures["pptx"] = tmp / "sample.pptx"

    return fixtures


def _verify_output(path: Path, dst_ext: str, *, pdf_password: str | None = None) -> str:
    if not path.exists() or path.stat().st_size == 0:
        raise AssertionError("Output missing or 0 bytes")

    ext = dst_ext.lower()
    if ext == "pdf":
        import pikepdf

        if pdf_password:
            with pikepdf.open(path, password=pdf_password) as pdf:
                return f"{len(pdf.pages)} page(s) (encrypted)"
        with pikepdf.open(path) as pdf:
            return f"{len(pdf.pages)} page(s)"
    if ext in {"png", "jpg", "jpeg", "webp", "gif", "bmp", "tiff", "ico", "avif", "heic", "heif"}:
        from PIL import Image

        with Image.open(path) as im:
            im.verify()
            return f"{im.format} {im.size[0]}x{im.size[1]}"
    if ext == "zip":
        with zipfile.ZipFile(path, "r") as zf:
            names = zf.namelist()
            if not names:
                raise AssertionError("Empty ZIP")
            return f"zip ({len(names)} file(s))"
    if ext == "json":
        json.loads(path.read_text(encoding="utf-8"))
        return "valid JSON"
    if ext in {"yaml", "yml"}:
        import yaml

        yaml.safe_load(path.read_text(encoding="utf-8"))
        return "valid YAML"
    if ext == "xml":
        import xmltodict

        xmltodict.parse(path.read_text(encoding="utf-8"))
        return "valid XML"
    if ext == "xlsx":
        import openpyxl

        wb = openpyxl.load_workbook(path)
        return f"xlsx ({len(wb.sheetnames)} sheet)"
    if ext == "docx":
        import docx

        doc = docx.Document(path)
        return f"docx ({len(doc.paragraphs)} para)"
    return f"{path.stat().st_size} bytes"


async def _run_case(
    label: str,
    converter: Any,
    src_path: Path,
    dst_path: Path,
    options: dict[str, Any] | None,
    verify_ext: str,
    *,
    pdf_password: str | None = None,
) -> AuditRow:
    tracemalloc.start()
    t0 = time.perf_counter()
    try:
        res = await converter.convert(src_path, dst_path, options or {})
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        _, peak = tracemalloc.get_traced_memory()
        tracemalloc.stop()
        note = _verify_output(res.output_path, verify_ext, pdf_password=pdf_password)
        if res.warnings:
            note += f"; warnings={res.warnings[0]}"
        return AuditRow(
            item=label,
            status="Registered+Working",
            converter=converter.name,
            time_ms=round(elapsed_ms, 1),
            peak_mb=round(peak / (1024 * 1024), 2),
            notes=note,
        )
    except Exception as exc:
        elapsed_ms = (time.perf_counter() - t0) * 1000.0
        _, peak = tracemalloc.get_traced_memory()
        tracemalloc.stop()
        msg = str(exc)
        if "requires Cairo native libraries" in msg:
            return AuditRow(
                item=label,
                status="skipped (tool missing locally)",
                converter=converter.name,
                time_ms=round(elapsed_ms, 1),
                peak_mb=round(peak / (1024 * 1024), 2),
                notes="Requires Cairo native library (libcairo) in Docker image",
            )
        return AuditRow(
            item=label,
            status="Registered+Broken",
            converter=converter.name,
            time_ms=round(elapsed_ms, 1),
            peak_mb=round(peak / (1024 * 1024), 2),
            notes=msg,
        )


async def run_audit() -> tuple[list[AuditRow], dict[str, bool]]:
    settings = get_settings()
    registry = build_default_registry(settings)

    has_soffice = shutil.which("soffice") is not None
    has_pandoc = shutil.which("pandoc") is not None
    has_agpl = settings.enable_agpl_pdf_tools

    tools_info = {
        "soffice": has_soffice,
        "pandoc": has_pandoc,
        "agpl_pdf_tools": has_agpl,
    }

    rows: list[AuditRow] = []

    with tempfile.TemporaryDirectory(prefix="convertly_cov_") as tmp_str:
        tmp = Path(tmp_str)
        fixtures = _create_fixtures(tmp)

        # 1. All registered pairs from /formats
        for idx, pair in enumerate(registry.list_pairs()):
            src, dst, conv_name = pair["source"], pair["target"], pair["converter"]
            conv = registry.get_converter(src, dst)
            assert conv is not None

            if (src, dst) == ("pdf", "pdf"):
                # Covered by explicit operations below
                continue

            src_file = fixtures.get(src)
            if src_file is None:
                rows.append(
                    AuditRow(
                        item=f"{src}->{dst}",
                        status="Not registered" if conv is None else "Skipped (no fixture)",
                        converter=conv_name,
                        time_ms=0.0,
                        peak_mb=0.0,
                        notes=f"No local fixture for .{src}",
                    )
                )
                continue

            out_file = tmp / f"pair_{idx}_{src}_to_{dst}.{dst}"
            opts: dict[str, Any] = {}
            if (src, dst) == ("pdf", "zip"):
                opts = {"action": "split", "ranges": ["1"]}
            rows.append(await _run_case(f"{src}->{dst}", conv, src_file, out_file, opts, dst))

        # 2. App-promised pairs that may be missing locally (LibreOffice / Pandoc / AGPL)
        promised_pairs = [
            ("png", "jpg"), ("jpg", "png"), ("jpg", "webp"), ("png", "webp"),
            ("webp", "png"), ("gif", "png"), ("tiff", "png"), ("bmp", "png"),
            ("ico", "png"), ("avif", "jpg"), ("heic", "jpg"), ("svg", "png"),
            ("docx", "pdf"), ("pdf", "docx"), ("xlsx", "csv"), ("csv", "xlsx"),
            ("pptx", "pdf"), ("pptx", "docx"), ("doc", "docx"), ("ppt", "pptx"),
            ("xls", "xlsx"), ("xls", "pdf"), ("doc", "pdf"), ("ppt", "pdf"),
            ("odt", "pdf"), ("ods", "pdf"), ("odp", "pdf"),
            ("docx", "odt"), ("docx", "rtf"), ("docx", "txt"), ("docx", "html"),
            ("json", "csv"), ("csv", "json"), ("xml", "json"), ("json", "xml"),
            ("yaml", "json"), ("json", "yaml"),
            ("txt", "docx"), ("html", "pdf"), ("md", "html"), ("md", "docx"),
            ("rtf", "docx"), ("epub", "pdf"), ("html", "docx"), ("epub", "docx"),
            ("docx", "epub"), ("docx", "md"),
        ]
        seen = {r.item for r in rows}
        for src, dst in promised_pairs:
            key = f"{src}->{dst}"
            if key in seen:
                continue
            if (src, dst) in _LIBREOFFICE_PAIRS and not has_soffice:
                rows.append(
                    AuditRow(
                        item=key,
                        status="skipped (tool missing locally)",
                        converter="office_libreoffice",
                        time_ms=0.0,
                        peak_mb=0.0,
                        notes="Requires LibreOffice (soffice) in Docker image",
                    )
                )
            elif src in _PANDOC_FORMAT_MAP and dst in _PANDOC_FORMAT_MAP and not has_pandoc:
                rows.append(
                    AuditRow(
                        item=key,
                        status="skipped (tool missing locally)",
                        converter="pandoc_markup",
                        time_ms=0.0,
                        peak_mb=0.0,
                        notes="Requires pandoc binary in Docker image",
                    )
                )
            elif src == "pdf" and dst in {"docx", "jpg", "png"} and not has_agpl:
                rows.append(
                    AuditRow(
                        item=key,
                        status="Not registered",
                        converter="pdf_toolkit",
                        time_ms=0.0,
                        peak_mb=0.0,
                        notes="Gated by ENABLE_AGPL_PDF_TOOLS=false",
                    )
                )
            else:
                rows.append(
                    AuditRow(
                        item=key,
                        status="Not registered",
                        converter="-",
                        time_ms=0.0,
                        peak_mb=0.0,
                        notes="No converter supports this pair",
                    )
                )

        # 3. Operations
        pdf_conv = registry.get_converter("pdf", "pdf")
        img_conv = registry.get_converter("png", "pdf")
        if pdf_conv:
            op_cases: list[tuple[str, Path, Path, dict[str, Any], str]] = [
                (
                    "op:merge_pdf",
                    fixtures["pdf"],
                    tmp / "op_merge.pdf",
                    {"action": "merge", "extra_input_paths": [str(fixtures["pdf2"])]},
                    "pdf",
                ),
                (
                    "op:split_pdf",
                    fixtures["pdf2"],
                    tmp / "op_split.zip",
                    {"action": "split", "ranges": ["1", "2"]},
                    "zip",
                ),
                (
                    "op:extract_pages",
                    fixtures["pdf2"],
                    tmp / "op_extract.pdf",
                    {"action": "extract", "pages": "1"},
                    "pdf",
                ),
                (
                    "op:rotate_pdf",
                    fixtures["pdf2"],
                    tmp / "op_rotate.pdf",
                    {"action": "rotate", "angle": 90, "pages": "1"},
                    "pdf",
                ),
                (
                    "op:compress_pdf",
                    fixtures["pdf2"],
                    tmp / "op_compress.pdf",
                    {"action": "compress", "preset": "ebook"},
                    "pdf",
                ),
                (
                    "op:protect_pdf",
                    fixtures["pdf"],
                    tmp / "op_protect.pdf",
                    {"action": "protect", "password": "secret"},
                    "pdf",
                ),
                (
                    "op:unlock_pdf",
                    fixtures["pdf_protected"],
                    tmp / "op_unlock.pdf",
                    {"action": "unlock", "password": "secret"},
                    "pdf",
                ),
                (
                    "op:pdf_to_txt",
                    fixtures["pdf"],
                    tmp / "op_txt.txt",
                    {},
                    "txt",
                ),
            ]
            for label, src_p, dst_p, opts, v_ext in op_cases:
                target_conv = registry.get_converter("pdf", v_ext) or pdf_conv
                pwd = "secret" if label == "op:protect_pdf" else None
                rows.append(
                    await _run_case(
                        label, target_conv, src_p, dst_p, opts, v_ext, pdf_password=pwd
                    )
                )

            if has_agpl:
                for img_fmt in ("jpg", "png"):
                    rows.append(
                        await _run_case(
                            f"op:pdf_to_{img_fmt}",
                            registry.get_converter("pdf", "zip") or pdf_conv,
                            fixtures["pdf2"],
                            tmp / f"op_pdf_{img_fmt}.zip",
                            {"action": "images", "image_format": img_fmt, "dpi": 100},
                            "zip",
                        )
                    )
            else:
                for img_fmt in ("jpg", "png"):
                    rows.append(
                        AuditRow(
                            item=f"op:pdf_to_{img_fmt}",
                            status="Not registered",
                            converter="pdf_toolkit",
                            time_ms=0.0,
                            peak_mb=0.0,
                            notes="Gated by ENABLE_AGPL_PDF_TOOLS=false",
                        )
                    )

        if img_conv:
            rows.append(
                await _run_case(
                    "op:images_to_pdf (mixed)",
                    img_conv,
                    fixtures["png"],
                    tmp / "op_imgs.pdf",
                    {"extra_input_paths": [str(fixtures["jpg"]), str(fixtures["webp"])]},
                    "pdf",
                )
            )
            rows.append(
                await _run_case(
                    "opt:image_quality_resize_rotate_strip",
                    registry.get_converter("png", "jpg") or img_conv,
                    fixtures["png"],
                    tmp / "opt_img.jpg",
                    {
                        "quality": 75,
                        "width": 16,
                        "height": 16,
                        "keep_aspect": True,
                        "rotate": 90,
                        "strip_metadata": True,
                    },
                    "jpg",
                )
            )

    return rows, tools_info


def write_matrix(rows: list[AuditRow], tools_info: dict[str, bool], out_path: Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    working = sum(1 for r in rows if r.status == "Registered+Working")
    broken = sum(1 for r in rows if r.status == "Registered+Broken")
    skipped = sum(1 for r in rows if r.status.startswith("skipped"))
    not_reg = sum(1 for r in rows if r.status == "Not registered")

    lines = [
        "# Convertly Backend Capability Matrix",
        "",
        (
            f"- Host tools detected: `soffice={tools_info['soffice']}`, "
            f"`pandoc={tools_info['pandoc']}`, "
            f"`ENABLE_AGPL_PDF_TOOLS={tools_info['agpl_pdf_tools']}`"
        ),
        (
            f"- Summary: **{working} Registered+Working**, **{broken} Registered+Broken**, "
            f"**{skipped} skipped (tool missing locally)**, **{not_reg} Not registered**"
        ),
        "",
        "| Item | Status | Converter | Time (ms) | Peak (MB) | Notes |",
        "|---|---|---|---:|---:|---|",
    ]
    for r in rows:
        notes = r.notes.replace("|", "\\|").replace("\n", " ")
        lines.append(
            f"| `{r.item}` | {r.status} | `{r.converter}` | "
            f"{r.time_ms:.1f} | {r.peak_mb:.2f} | {notes} |"
        )

    lines.extend(
        [
            "",
            "## Gap & Free-Tier Feasibility Notes (512 MB Render Free Tier)",
            (
                "- **HTML → PDF**: Feasible via LibreOffice Writer/Web "
                '(`("html", "pdf")` added to `_LIBREOFFICE_PAIRS` in Step 8) '
                "or existing Pandoc/HTML path without adding LaTeX."
            ),
            (
                "- **EPUB → PDF**: Not feasible cleanly on 512 MB free tier without "
                "a heavy LaTeX/WeasyPrint engine; keep unregistered unless an engine "
                "is explicitly approved."
            ),
            (
                "- **PDF → JPG/PNG & PDF → DOCX**: Implemented in `PdfToolkitConverter`; "
                "gated behind `ENABLE_AGPL_PDF_TOOLS=true` (PyMuPDF + `pdf2docx`)."
            ),
            (
                "- **LibreOffice & Pandoc pairs**: Marked "
                "`skipped (tool missing locally)` on Windows; re-run "
                "`scripts/coverage_check.py` inside the Docker container to verify."
            ),
        ]
    )
    out_path.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    audit_rows, info = asyncio.run(run_audit())
    matrix_path = REPO_ROOT / "docs" / "capability-matrix.md"
    write_matrix(audit_rows, info, matrix_path)
    print(f"Wrote {len(audit_rows)} rows to {matrix_path}")
    broken_rows = [r for r in audit_rows if r.status == "Registered+Broken"]
    if broken_rows:
        print("BROKEN:")
        for b in broken_rows:
            print(f"  - {b.item}: {b.notes}")
        sys.exit(1)
