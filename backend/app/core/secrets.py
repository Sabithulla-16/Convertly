"""Secrets redaction helpers for logs, Sentry events, and persisted job options."""

import logging
import re
from typing import Any

REDACTED = "[REDACTED]"
SECRET_OPTION_KEYS: frozenset[str] = frozenset(
    {"password", "owner_password", "user_password", "token", "secret", "api_key"}
)
_SENSITIVE_KEY_PATTERN = re.compile(
    r"(password|passwd|token|secret|api[_-]?key|authorization)", re.IGNORECASE
)
_INLINE_SECRET_PATTERN = re.compile(
    r"(?i)\b(password|passwd|token|authorization|api[_-]?key)\s*[:=]\s*(['\"]?)([^'\"\s,}]+)\2"
)


def strip_secrets(options: dict[str, Any] | None) -> dict[str, Any]:
    """Return a copy of options with any secret keys removed (never persisted to DB)."""
    if not options:
        return {}
    cleaned: dict[str, Any] = {}
    for key, value in options.items():
        if _SENSITIVE_KEY_PATTERN.search(str(key)):
            continue
        if isinstance(value, dict):
            cleaned[key] = strip_secrets(value)
        else:
            cleaned[key] = value
    return cleaned


def split_secret_options(options: dict[str, Any] | None) -> tuple[dict[str, Any], dict[str, Any]]:
    """Split options into (persisted_non_secrets, memory_only_secrets)."""
    if not options:
        return {}, {}
    persisted: dict[str, Any] = {}
    secrets: dict[str, Any] = {}
    for key, value in options.items():
        if _SENSITIVE_KEY_PATTERN.search(str(key)):
            secrets[key] = value
        else:
            persisted[key] = value
    return persisted, secrets


def redact_text(text: str) -> str:
    """Redact inline key=value or key: value secrets in log/error strings."""
    return _INLINE_SECRET_PATTERN.sub(lambda m: f"{m.group(1)}={REDACTED}", text)


def redact_mapping(data: Any) -> Any:
    """Recursively redact sensitive keys in dicts/lists (for Sentry & structured logs)."""
    if isinstance(data, dict):
        out: dict[Any, Any] = {}
        for k, v in data.items():
            if _SENSITIVE_KEY_PATTERN.search(str(k)):
                out[k] = REDACTED
            else:
                out[k] = redact_mapping(v)
        return out
    if isinstance(data, list):
        return [redact_mapping(item) for item in data]
    if isinstance(data, str):
        return redact_text(data)
    return data


class RedactingFilter(logging.Filter):
    """Logging filter that redacts passwords, tokens, keys, and authorization headers."""

    def filter(self, record: logging.LogRecord) -> bool:
        if isinstance(record.msg, str):
            record.msg = redact_text(record.msg)
        if record.args:
            if isinstance(record.args, dict):
                record.args = redact_mapping(record.args)
            elif isinstance(record.args, tuple):
                record.args = tuple(
                    redact_text(a) if isinstance(a, str) else redact_mapping(a)
                    for a in record.args
                )
        return True


def redact_sentry_event(event: dict[str, Any], _hint: Any = None) -> dict[str, Any]:
    """Sentry before_send hook that scrubs sensitive fields."""
    return redact_mapping(event)
