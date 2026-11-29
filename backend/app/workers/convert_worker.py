"""Isolated subprocess entrypoint for executing a single file conversion.

Running conversions in a fresh Python subprocess keeps FastAPI/Uvicorn's RSS
below ~120 MB and ensures C-extension allocations are reclaimed by the OS on exit.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
from pathlib import Path
from typing import Any

from app.converters.base import ConversionError
from app.converters.registry import build_default_registry
from app.core.config import get_settings


def _write_result(result_path: Path, payload: dict[str, Any]) -> None:
    result_path.write_text(json.dumps(payload), encoding="utf-8")


async def _run(args: argparse.Namespace) -> int:
    settings = get_settings()
    registry = build_default_registry(settings)
    converter = registry.get_converter(args.source_format, args.target_format)
    result_path = Path(args.result_json)

    if converter is None:
        _write_result(
            result_path,
            {
                "ok": False,
                "error_type": "conversion",
                "error": (
                    f"No converter available for "
                    f"{args.source_format} -> {args.target_format}."
                ),
            },
        )
        return 1

    options: dict[str, Any] = {}
    if args.options_json:
        options = json.loads(args.options_json)

    try:
        res = await converter.convert(Path(args.input_path), Path(args.output_path), options)
        _write_result(
            result_path,
            {
                "ok": True,
                "output_path": str(res.output_path),
                "output_paths": [str(p) for p in res.output_paths],
                "warnings": res.warnings,
            },
        )
        return 0
    except MemoryError:
        _write_result(
            result_path,
            {
                "ok": False,
                "error_type": "oom",
                "error": "Conversion ran out of memory.",
            },
        )
        return 137
    except ConversionError as exc:
        _write_result(
            result_path,
            {
                "ok": False,
                "error_type": "conversion",
                "retryable": exc.retryable,
                "error": str(exc),
            },
        )
        return 1
    except Exception as exc:
        _write_result(
            result_path,
            {
                "ok": False,
                "error_type": "unexpected",
                "error": f"Conversion failed: {exc}",
            },
        )
        return 1


def main() -> int:
    """CLI entrypoint invoked by subprocess_runner."""
    parser = argparse.ArgumentParser(description="Isolated conversion worker")
    parser.add_argument("--input-path", required=True)
    parser.add_argument("--output-path", required=True)
    parser.add_argument("--source-format", required=True)
    parser.add_argument("--target-format", required=True)
    parser.add_argument("--options-json", default="{}")
    parser.add_argument("--result-json", required=True)
    args = parser.parse_args()
    return asyncio.run(_run(args))


if __name__ == "__main__":
    sys.exit(main())
