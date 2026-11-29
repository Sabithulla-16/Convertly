"""FastAPI application factory and middleware setup."""

import logging
import time
from contextlib import asynccontextmanager
from uuid import uuid4

from fastapi import FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from slowapi import _rate_limit_exceeded_handler
from slowapi.errors import RateLimitExceeded

from app.api.formats import router as formats_router
from app.api.health import router as health_router
from app.api.jobs import router as jobs_router
from app.api.uploads import router as uploads_router
from app.converters.office import cleanup_leftover_soffice_processes
from app.converters.registry import ConverterRegistry, build_default_registry
from app.core.config import Settings, get_settings
from app.core.exceptions import register_exception_handlers
from app.core.logging import configure_logging, request_id_ctx
from app.core.secrets import redact_sentry_event
from app.core.security import limiter
from app.services.cleanup_service import CleanupService
from app.services.job_service import JobService
from app.services.storage_service import StorageService
from app.services.supabase_client import SupabaseConfigError, get_supabase_client
from app.utils.temp_files import sweep_stale_temp_dirs
from app.workers.queue import JobQueue
from app.workers.runner import JobRunner

logger = logging.getLogger(__name__)


def create_app(
    settings: Settings | None = None,
    registry: ConverterRegistry | None = None,
) -> FastAPI:
    """Create and configure the FastAPI application instance."""
    resolved_settings = settings or get_settings()
    resolved_registry = registry or build_default_registry(resolved_settings)
    job_queue = JobQueue()

    configure_logging(
        log_level=resolved_settings.log_level,
        json_logs=resolved_settings.environment == "production",
    )

    if resolved_settings.sentry_dsn:
        import sentry_sdk

        sentry_sdk.init(
            dsn=resolved_settings.sentry_dsn,
            environment=resolved_settings.environment,
            traces_sample_rate=0.1,
            before_send=redact_sentry_event,
        )

    runner = JobRunner(
        queue=job_queue,
        registry=resolved_registry,
        storage_factory=lambda: StorageService(
            client=get_supabase_client(resolved_settings),
            uploads_bucket=resolved_settings.supabase_uploads_bucket,
            results_bucket=resolved_settings.supabase_results_bucket,
        ),
        job_service_factory=lambda: JobService(
            client=get_supabase_client(resolved_settings),
        ),
        timeout_seconds=resolved_settings.job_timeout_seconds,
        max_retries=resolved_settings.job_max_retries,
        retry_backoff_seconds=resolved_settings.job_retry_backoff_seconds,
        poll_interval_seconds=resolved_settings.queue_poll_interval_seconds,
    )

    @asynccontextmanager
    async def lifespan(application: FastAPI):
        scheduler = None
        if resolved_settings.enable_in_app_cleanup_scheduler:
            from apscheduler.schedulers.asyncio import AsyncIOScheduler

            async def _run_scheduled_cleanup() -> None:
                try:
                    client = get_supabase_client(resolved_settings)
                except SupabaseConfigError:
                    return
                service = CleanupService(
                    client=client,
                    uploads_bucket=resolved_settings.supabase_uploads_bucket,
                    results_bucket=resolved_settings.supabase_results_bucket,
                    ttl_hours=resolved_settings.file_ttl_hours,
                )
                await service.run_cleanup()

            scheduler = AsyncIOScheduler()
            scheduler.add_job(
                _run_scheduled_cleanup,
                "interval",
                minutes=resolved_settings.cleanup_interval_minutes,
                id="in-app-cleanup",
                replace_existing=True,
            )
            scheduler.start()

        sweep_stale_temp_dirs()
        cleanup_leftover_soffice_processes()
        await runner.start_with_recovery()
        try:
            yield
        finally:
            await runner.stop()
            if scheduler is not None:
                scheduler.shutdown(wait=False)

    app = FastAPI(
        title=resolved_settings.app_name,
        version=resolved_settings.app_version,
        debug=resolved_settings.debug,
        lifespan=lifespan,
    )
    if settings is not None:
        app.dependency_overrides[get_settings] = lambda: resolved_settings
    app.state.converter_registry = resolved_registry
    app.state.job_queue = job_queue
    app.state.job_runner = runner
    app.state.limiter = limiter
    app.add_exception_handler(RateLimitExceeded, _rate_limit_exceeded_handler)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=resolved_settings.cors_origins,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.middleware("http")
    async def request_id_logging_middleware(request: Request, call_next) -> Response:
        """Attach a correlation request ID to logs and response headers."""
        request_id = request.headers.get("X-Request-ID") or uuid4().hex
        token = request_id_ctx.set(request_id)
        start_time = time.perf_counter()
        try:
            response: Response = await call_next(request)
            elapsed_ms = (time.perf_counter() - start_time) * 1000
            response.headers["X-Request-ID"] = request_id
            logger.info(
                "%s %s -> %s (%.2f ms)",
                request.method,
                request.url.path,
                response.status_code,
                elapsed_ms,
            )
            return response
        finally:
            request_id_ctx.reset(token)

    register_exception_handlers(app)
    app.include_router(health_router)
    app.include_router(formats_router)
    app.include_router(uploads_router)
    app.include_router(jobs_router)

    return app


app = create_app()
