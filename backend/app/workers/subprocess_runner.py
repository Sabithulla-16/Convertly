"""Subprocess isolation wrapper with RLIMIT_AS/RLIMIT_CPU, timeout, and OOM detection."""

import asyncio
import json
import sys
from pathlib import Path
from typing import Any

from app.converters.base import ConversionError, ConversionResult
from app.core.limits import kill_process_group, make_subprocess_resource_limiter

_OOM_EXIT_CODES = frozenset({-9, 137, -6, 134})


async def run_conversion_in_subprocess(
    *,
    input_path: Path,
    output_path: Path,
    source_format: str,
    target_format: str,
    options: dict[str, Any] | None = None,
    timeout_seconds: int = 90,
    cpu_limit_seconds: int = 90,
    memory_limit_mb: int = 350,
) -> ConversionResult:
    """Execute a conversion in a resource-limited subprocess with wall-clock timeout."""
    result_json_path = output_path.parent / f"{output_path.stem}_worker_result.json"
    serialized_options = json.dumps(options or {}, default=str)

    cmd = [
        sys.executable,
        "-m",
        "app.workers.convert_worker",
        "--input-path",
        str(input_path),
        "--output-path",
        str(output_path),
        "--source-format",
        source_format,
        "--target-format",
        target_format,
        "--options-json",
        serialized_options,
        "--result-json",
        str(result_json_path),
    ]

    # RLIMIT_AS caps virtual address space (mmap reservations by OpenBLAS, LibreOffice,
    # glibc arenas) rather than physical RSS and causes false OOMs on 64-bit Linux.
    # Enforce CPU + wall-clock limits here while system RAM is guarded by check_memory_pressure.
    preexec_fn = make_subprocess_resource_limiter(
        cpu_seconds=cpu_limit_seconds,
        memory_bytes=None,
    )
    spawn_kwargs: dict[str, Any] = {
        "stdout": asyncio.subprocess.PIPE,
        "stderr": asyncio.subprocess.PIPE,
    }
    if not sys.platform.startswith("win"):  # pragma: no cover - POSIX session isolation
        spawn_kwargs["start_new_session"] = True
        if preexec_fn is not None:
            spawn_kwargs["preexec_fn"] = preexec_fn

    proc = await asyncio.create_subprocess_exec(*cmd, **spawn_kwargs)

    try:
        stdout, stderr = await asyncio.wait_for(proc.communicate(), timeout=timeout_seconds)
    except asyncio.TimeoutError as exc:
        await kill_process_group(proc)
        raise ConversionError(
            f"Conversion timed out after {timeout_seconds}s. "
            "Try a smaller or simpler file."
        ) from exc

    parsed_result: dict[str, Any] | None = None
    if result_json_path.exists():
        try:
            parsed_result = json.loads(result_json_path.read_text(encoding="utf-8"))
        except Exception:
            parsed_result = None
        finally:
            result_json_path.unlink(missing_ok=True)

    if proc.returncode in _OOM_EXIT_CODES or (
        parsed_result and parsed_result.get("error_type") == "oom"
    ):
        raise ConversionError(
            f"Conversion ran out of memory (limit {memory_limit_mb} MB). "
            "Try a smaller or lower-resolution file."
        )

    if proc.returncode != 0:
        if parsed_result and parsed_result.get("error"):
            raise ConversionError(
                str(parsed_result["error"]),
                retryable=bool(parsed_result.get("retryable", False)),
            )
        err_text = stderr.decode("utf-8", errors="replace").strip()
        out_text = stdout.decode("utf-8", errors="replace").strip()
        detail = err_text or out_text or f"worker exited with code {proc.returncode}"
        raise ConversionError(f"Conversion failed: {detail}")

    final_output = (
        Path(parsed_result["output_path"])
        if parsed_result and parsed_result.get("output_path")
        else output_path
    )
    final_outputs = (
        [Path(p) for p in parsed_result.get("output_paths", [])]
        if parsed_result
        else []
    )
    warnings = list(parsed_result.get("warnings", [])) if parsed_result else []
    return ConversionResult(
        output_path=final_output,
        output_paths=final_outputs,
        warnings=warnings,
    )
