"""Structured data format conversions: CSV, JSON, XML, YAML, and XLSX."""

import asyncio
import json
from pathlib import Path
from typing import TYPE_CHECKING, Any

from app.converters.base import BaseConverter, ConversionError, ConversionResult

if TYPE_CHECKING:
    import pandas as pd

DATA_FORMATS: frozenset[str] = frozenset({"csv", "json", "xml", "yaml", "yml", "xlsx"})


class DataFormatsConverter(BaseConverter):
    """Converts between CSV, JSON, XML, YAML, and XLSX with row limits."""

    name = "data_formats"

    def __init__(self, *, max_rows: int = 50_000) -> None:
        self._max_rows = max_rows

    def supported_pairs(self) -> set[tuple[str, str]]:
        return {
            (src, dst)
            for src in DATA_FORMATS
            for dst in DATA_FORMATS
            if src != dst
        }

    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        return await asyncio.to_thread(self._convert_sync, input_path, output_path)

    def _convert_sync(self, input_path: Path, output_path: Path) -> ConversionResult:
        src_ext = input_path.suffix.lower().lstrip(".")
        dst_ext = output_path.suffix.lower().lstrip(".")

        data = self._load_data(input_path, src_ext)
        self._save_data(data, output_path, dst_ext)
        return ConversionResult(output_path=output_path)

    def _enforce_row_limit(self, count: int) -> None:
        if count > self._max_rows:
            raise ConversionError(
                f"Dataset has {count} rows, exceeding the maximum of {self._max_rows} rows."
            )

    def _load_data(self, input_path: Path, src_ext: str) -> Any:
        import pandas as pd
        import xmltodict
        import yaml

        try:
            if src_ext == "csv":
                df = pd.read_csv(input_path, nrows=self._max_rows + 1)
                self._enforce_row_limit(len(df))
                return df.to_dict(orient="records")

            if src_ext == "xlsx":
                df = pd.read_excel(input_path, engine="openpyxl", nrows=self._max_rows + 1)
                self._enforce_row_limit(len(df))
                return df.to_dict(orient="records")

            raw_text = input_path.read_text(encoding="utf-8")

            if src_ext == "json":
                parsed = json.loads(raw_text)
            elif src_ext in {"yaml", "yml"}:
                parsed = yaml.safe_load(raw_text)
            elif src_ext == "xml":
                upper_header = raw_text[:4096].upper()
                if "<!DOCTYPE" in upper_header or "<!ENTITY" in upper_header:
                    raise ConversionError("XML DOCTYPE/ENTITY declarations are not allowed.")
                parsed = xmltodict.parse(raw_text)
            else:
                raise ConversionError(f"Unsupported data source format: .{src_ext}")
        except ConversionError:
            raise
        except Exception as exc:
            raise ConversionError(f"Failed to parse .{src_ext} file: {exc}") from exc

        if isinstance(parsed, list):
            self._enforce_row_limit(len(parsed))
        return parsed

    def _to_dataframe(self, data: Any) -> "pd.DataFrame":
        import pandas as pd

        if isinstance(data, list):
            self._enforce_row_limit(len(data))
            return pd.DataFrame(data)
        if isinstance(data, dict):
            # Unwrap common single-root XML containers like {"root": {"item": [...]}}
            if len(data) == 1:
                only_val = next(iter(data.values()))
                if isinstance(only_val, list):
                    self._enforce_row_limit(len(only_val))
                    return pd.DataFrame(only_val)
                if isinstance(only_val, dict) and len(only_val) == 1:
                    nested = next(iter(only_val.values()))
                    if isinstance(nested, list):
                        self._enforce_row_limit(len(nested))
                        return pd.DataFrame(nested)
            return pd.DataFrame([data])
        return pd.DataFrame([{"value": data}])

    def _save_data(self, data: Any, output_path: Path, dst_ext: str) -> None:
        import xmltodict
        import yaml

        try:
            if dst_ext == "csv":
                df = self._to_dataframe(data)
                df.to_csv(output_path, index=False)
                return

            if dst_ext == "xlsx":
                df = self._to_dataframe(data)
                df.to_excel(output_path, index=False, engine="openpyxl")
                return

            if dst_ext == "json":
                output_path.write_text(
                    json.dumps(data, indent=2, ensure_ascii=False, default=str),
                    encoding="utf-8",
                )
                return

            if dst_ext in {"yaml", "yml"}:
                output_path.write_text(
                    yaml.safe_dump(data, sort_keys=False, allow_unicode=True),
                    encoding="utf-8",
                )
                return

            if dst_ext == "xml":
                if isinstance(data, list):
                    xml_payload = {"root": {"item": data}}
                elif isinstance(data, dict) and len(data) == 1:
                    xml_payload = data
                else:
                    xml_payload = {"root": data}
                output_path.write_text(
                    xmltodict.unparse(xml_payload, pretty=True),
                    encoding="utf-8",
                )
                return
        except ConversionError:
            raise
        except Exception as exc:
            raise ConversionError(f"Failed to write .{dst_ext} file: {exc}") from exc

        raise ConversionError(f"Unsupported data target format: .{dst_ext}")
