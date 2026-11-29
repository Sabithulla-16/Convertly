"""Resource, ZIP-bomb, and subprocess execution limits."""

import asyncio
import os
import shutil
import signal
import sys
import tempfile
import zipfile
from collections.abc import Callable
from pathlib import Path

import psutil
from fastapi import HTTPException, status

from app.core.config import Settings

try:
    import resource
except ImportError:  # pragma: no cover - Windows does not provide resource
    resource = None  # type: ignore[assignment]


class ZipBombError(ValueError):
    """Raised when a ZIP-based container fails safety checks."""


def validate_zip_safety(
    file_path: Path,
    *,
    max_uncompressed_bytes: int = 150 * 1024 * 1024,
    max_entries: int = 5000,
    max_ratio: float = 100.0,
) -> None:
    """Inspect a ZIP-based file (DOCX/XLSX/PPTX/EPUB/ODF) for bombs and traversal."""
    try:
        with zipfile.ZipFile(file_path, "r") as zf:
            infos = zf.infolist()
            if len(infos) > max_entries:
                raise ZipBombError(
                    f"Archive contains {len(infos)} entries (max {max_entries})."
                )

            total_uncompressed = 0
            total_compressed = 0
            for info in infos:
                normalized = info.filename.replace("\\", "/")
                if normalized.startswith("/") or ".." in normalized.split("/"):
                    raise ZipBombError(
                        f"Archive contains unsafe path traversal entry: {info.filename}"
                    )
                total_uncompressed += info.file_size
                total_compressed += max(info.compress_size, 1)

            if total_uncompressed > max_uncompressed_bytes:
                raise ZipBombError(
                    "Archive uncompressed size exceeds the permitted safety limit."
                )

            ratio = total_uncompressed / max(total_compressed, 1)
            if ratio > max_ratio:
                raise ZipBombError(
                    f"Archive compression ratio ({ratio:.1f}x) exceeds safety limit ({max_ratio}x)."
                )
    except zipfile.BadZipFile as exc:
        raise ZipBombError("File is not a valid ZIP-based archive.") from exc


def make_subprocess_resource_limiter(
    *,
    cpu_seconds: int = 90,
    memory_bytes: int | None = 350 * 1024 * 1024,
) -> Callable[[], None] | None:
    """Return a POSIX preexec_fn enforcing CPU/memory limits, or None on Windows."""
    if resource is None or sys.platform.startswith("win"):
        return None

    def _apply_limits() -> None:  # pragma: no cover - Linux/Docker only
        resource.setrlimit(resource.RLIMIT_CPU, (cpu_seconds, cpu_seconds))
        if memory_bytes is not None and memory_bytes > 0:
            resource.setrlimit(resource.RLIMIT_AS, (memory_bytes, memory_bytes))

    return _apply_limits


async def kill_process_group(proc: asyncio.subprocess.Process) -> None:
    """Terminate an entire subprocess group on POSIX, or kill the process on Windows."""
    if proc.returncode is not None:
        return
    if not sys.platform.startswith("win") and hasattr(os, "killpg"):  # pragma: no cover
        pid = getattr(proc, "pid", None)
        if pid is not None:
            try:
                os.killpg(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        else:
            try:
                proc.kill()
            except ProcessLookupError:
                pass
    else:
        try:
            proc.kill()
        except ProcessLookupError:
            pass
    await proc.wait()


def check_memory_pressure(settings: Settings) -> None:
    """Reject new work with 503 + Retry-After when system RAM is under pressure."""
    mem = psutil.virtual_memory()
    available_mb = mem.available / (1024 * 1024)
    if mem.percent >= settings.max_memory_percent or available_mb < settings.min_free_memory_mb:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                f"Server memory is currently busy ({mem.percent:.1f}% used, "
                f"{available_mb:.0f} MB free). Please retry shortly."
            ),
            headers={"Retry-After": str(settings.admission_retry_after_seconds)},
        )


def check_queue_capacity(queued_count: int, settings: Settings) -> None:
    """Reject new jobs with 503 + Retry-After when queue depth reaches max_queue_depth."""
    if queued_count >= settings.max_queue_depth:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                f"Conversion queue is full ({queued_count}/{settings.max_queue_depth}). "
                "Please retry shortly."
            ),
            headers={"Retry-After": str(settings.admission_retry_after_seconds)},
        )


def check_disk_space(settings: Settings, path: Path | None = None) -> None:
    """Reject new uploads/jobs with 503 + Retry-After if free ephemeral disk is low."""
    target = path or Path(tempfile.gettempdir())
    usage = shutil.disk_usage(target)
    free_mb = usage.free / (1024 * 1024)
    if free_mb < settings.min_free_disk_mb:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=(
                f"Insufficient temporary disk space ({free_mb:.0f} MB free, "
                f"need {settings.min_free_disk_mb} MB). Please retry shortly."
            ),
            headers={"Retry-After": str(settings.admission_retry_after_seconds)},
        )
