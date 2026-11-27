"""Standalone 24-hour cleanup script for Render Cron Jobs.

Usage (inside backend/ with venv activated):
    python -m scripts.cleanup
"""

import asyncio
import logging

from app.core.config import get_settings
from app.core.logging import configure_logging
from app.services.cleanup_service import CleanupService
from app.services.supabase_client import get_supabase_client

logger = logging.getLogger(__name__)


async def main() -> None:
    """Run one cleanup pass against Supabase Storage and Postgres."""
    settings = get_settings()
    configure_logging(
        log_level=settings.log_level,
        json_logs=settings.environment == "production",
    )
    client = get_supabase_client(settings)
    service = CleanupService(
        client=client,
        uploads_bucket=settings.supabase_uploads_bucket,
        results_bucket=settings.supabase_results_bucket,
        ttl_hours=settings.file_ttl_hours,
    )
    report = await service.run_cleanup()
    logger.info("Cleanup script finished: %s", report)


if __name__ == "__main__":
    asyncio.run(main())
