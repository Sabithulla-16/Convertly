"""Global exception handlers and standardized error responses."""

import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from app.core.logging import request_id_ctx

logger = logging.getLogger(__name__)


def _error_payload(code: str, message: str, details: object = None) -> dict[str, object]:
    """Build a consistent error response body."""
    payload: dict[str, object] = {
        "error": {
            "code": code,
            "message": message,
            "request_id": request_id_ctx.get(),
        }
    }
    if details is not None:
        payload["error"]["details"] = details  # type: ignore[index]
    return payload


def register_exception_handlers(app: FastAPI) -> None:
    """Attach global HTTP, validation, and unhandled exception handlers."""

    @app.exception_handler(StarletteHTTPException)
    async def http_exception_handler(
        request: Request,
        exc: StarletteHTTPException,
    ) -> JSONResponse:
        if isinstance(exc.detail, dict):
            code = str(exc.detail.get("code", f"http_{exc.status_code}"))
            message = str(exc.detail.get("message", ""))
            field = exc.detail.get("field")
            details = {"field": field} if field is not None else None
            return JSONResponse(
                status_code=exc.status_code,
                headers=getattr(exc, "headers", None),
                content=_error_payload(code=code, message=message, details=details),
            )
        return JSONResponse(
            status_code=exc.status_code,
            headers=getattr(exc, "headers", None),
            content=_error_payload(
                code=f"http_{exc.status_code}",
                message=str(exc.detail),
            ),
        )

    @app.exception_handler(RequestValidationError)
    async def validation_exception_handler(
        request: Request,
        exc: RequestValidationError,
    ) -> JSONResponse:
        return JSONResponse(
            status_code=422,
            content=_error_payload(
                code="validation_error",
                message="Request validation failed.",
                details=exc.errors(),
            ),
        )

    @app.exception_handler(Exception)
    async def unhandled_exception_handler(
        request: Request,
        exc: Exception,
    ) -> JSONResponse:
        logger.exception("Unhandled exception on %s %s", request.method, request.url.path)
        return JSONResponse(
            status_code=500,
            content=_error_payload(
                code="internal_server_error",
                message="An unexpected internal error occurred.",
            ),
        )
