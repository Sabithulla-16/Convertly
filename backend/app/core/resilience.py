"""Resilience helpers: bounded async retries with exponential backoff and jitter."""

import asyncio
import logging
import random
from collections.abc import Awaitable, Callable
from typing import TypeVar

import httpx

logger = logging.getLogger(__name__)
T = TypeVar("T")

TRANSIENT_EXCEPTIONS: tuple[type[BaseException], ...] = (
    httpx.TimeoutException,
    httpx.TransportError,
    TimeoutError,
    ConnectionError,
    OSError,
)


async def retry_async(
    operation: Callable[[], Awaitable[T]],
    *,
    attempts: int = 3,
    base_delay: float = 0.3,
    max_delay: float = 4.0,
    retry_on: tuple[type[BaseException], ...] = TRANSIENT_EXCEPTIONS,
    operation_name: str = "external_call",
) -> T:
    """Execute an async callable with bounded exponential backoff + jitter."""
    last_exc: BaseException | None = None
    for attempt in range(1, max(1, attempts) + 1):
        try:
            return await operation()
        except retry_on as exc:
            last_exc = exc
            if attempt >= attempts:
                break
            delay = min(max_delay, base_delay * (2 ** (attempt - 1)))
            jitter = random.uniform(0.0, delay * 0.25)
            logger.warning(
                "%s failed (attempt %d/%d): %s; retrying in %.2fs",
                operation_name,
                attempt,
                attempts,
                exc,
                delay + jitter,
            )
            await asyncio.sleep(delay + jitter)
    assert last_exc is not None
    raise last_exc
