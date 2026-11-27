"""Scoped temporary directory helpers with guaranteed cleanup and startup sweep."""

import logging
import shutil
import tempfile
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from pathlib import Path

logger = logging.getLogger(__name__)
_TEMP_PREFIXES = ("valtry_", "lo_profile_")


@asynccontextmanager
async def job_temp_dir(job_id: str) -> AsyncIterator[Path]:
    """Create an isolated temp directory for a job and always remove it on exit."""
    temp_path = Path(tempfile.mkdtemp(prefix=f"valtry_{job_id}_"))
    try:
        yield temp_path
    finally:
        shutil.rmtree(temp_path, ignore_errors=True)


def sweep_stale_temp_dirs(base_dir: Path | None = None) -> int:
    """Remove leftover job/LibreOffice temp directories from /tmp on startup."""
    root = base_dir or Path(tempfile.gettempdir())
    removed = 0
    if not root.exists():
        return 0
    for entry in root.iterdir():
        if entry.is_dir() and entry.name.startswith(_TEMP_PREFIXES):
            shutil.rmtree(entry, ignore_errors=True)
            removed += 1
    if removed:
        logger.info("Swept %d stale temp director(y/ies) from %s", removed, root)
    return removed
