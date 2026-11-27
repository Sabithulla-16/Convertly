"""Phase 7 tests for PandocConverter and DataFormatsConverter."""

import json
from pathlib import Path
from unittest.mock import patch

import pytest

from app.converters.base import ConversionError
from app.converters.data_formats import DataFormatsConverter
from app.converters.pandoc_conv import PandocConverter


@pytest.mark.anyio
async def test_data_formats_roundtrip_csv_json_yaml_xml_xlsx(tmp_path: Path) -> None:
    """CSV -> JSON -> YAML -> XML -> XLSX -> CSV preserves structured records."""
    csv_in = tmp_path / "users.csv"
    csv_in.write_text("name,score\nAlice,95\nBob,88\n", encoding="utf-8")

    json_out = tmp_path / "users.json"
    yaml_out = tmp_path / "users.yaml"
    xml_out = tmp_path / "users.xml"
    xlsx_out = tmp_path / "users.xlsx"
    csv_out = tmp_path / "users_back.csv"

    conv = DataFormatsConverter(max_rows=100)
    await conv.convert(csv_in, json_out)
    assert json.loads(json_out.read_text(encoding="utf-8"))[0]["name"] == "Alice"

    await conv.convert(json_out, yaml_out)
    assert "Alice" in yaml_out.read_text(encoding="utf-8")

    await conv.convert(yaml_out, xml_out)
    assert "<name>Alice</name>" in xml_out.read_text(encoding="utf-8")

    await conv.convert(xml_out, xlsx_out)
    assert xlsx_out.exists() and xlsx_out.stat().st_size > 0

    await conv.convert(xlsx_out, csv_out)
    assert "Bob,88" in csv_out.read_text(encoding="utf-8")


@pytest.mark.anyio
async def test_data_formats_enforces_row_limit(tmp_path: Path) -> None:
    """Datasets exceeding max_rows are rejected with ConversionError."""
    csv_in = tmp_path / "many.csv"
    csv_in.write_text("id\n1\n2\n3\n4\n", encoding="utf-8")

    conv = DataFormatsConverter(max_rows=3)
    with pytest.raises(ConversionError, match="exceeding the maximum of 3 rows"):
        await conv.convert(csv_in, tmp_path / "many.json")


@pytest.mark.anyio
async def test_pandoc_feature_flag_and_sandbox_conversion(tmp_path: Path) -> None:
    """PandocConverter respects enable_pandoc and passes --sandbox to pypandoc."""
    disabled = PandocConverter(enable_pandoc=False)
    assert disabled.supported_pairs() == set()

    md_in = tmp_path / "doc.md"
    md_in.write_text("# Hello\n\nWorld", encoding="utf-8")
    html_out = tmp_path / "doc.html"

    def fake_convert_file(
        source_file: str,
        to: str,
        format: str,
        outputfile: str,
        extra_args: list[str],
    ) -> str:
        assert "--sandbox" in extra_args
        assert format == "markdown"
        assert to == "html"
        Path(outputfile).write_text("<h1>Hello</h1><p>World</p>", encoding="utf-8")
        return ""

    enabled = PandocConverter(enable_pandoc=True)
    with (
        patch.object(PandocConverter, "is_available", return_value=True),
        patch("pypandoc.convert_file", side_effect=fake_convert_file),
    ):
        res = await enabled.convert(md_in, html_out)

    assert res.output_path == html_out
    assert "<h1>Hello</h1>" in html_out.read_text(encoding="utf-8")
