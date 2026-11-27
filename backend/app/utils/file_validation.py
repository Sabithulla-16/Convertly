"""Filename sanitisation, extension/size validation, and IP hashing."""

import hashlib
import hmac
import re
from pathlib import PurePosixPath, PureWindowsPath

from app.core.config import Settings

_UNSAFE_FILENAME_RE = re.compile(r"[^A-Za-z0-9._-]+")


class FileValidationError(ValueError):
    """Raised when an uploaded file fails name, extension, or size checks."""


def sanitize_filename(filename: str) -> str:
    """Strip path components and unsafe characters from a user-supplied filename."""
    raw = filename.strip()
    if not raw:
        raise FileValidationError("Filename must not be empty.")

    # Reject explicit traversal segments before taking the basename.
    if ".." in raw.replace("\\", "/").split("/"):
        raise FileValidationError("Invalid filename: path traversal is not allowed.")

    name = PureWindowsPath(PurePosixPath(raw).name).name
    if not name or name in {".", ".."}:
        raise FileValidationError("Invalid filename.")

    cleaned = _UNSAFE_FILENAME_RE.sub("_", name).strip("._")
    if not cleaned or "." not in cleaned:
        raise FileValidationError("Filename must include a valid file extension.")

    return cleaned[:200]


def extract_extension(filename: str) -> str:
    """Return the normalized lowercase extension without a leading dot."""
    if "." not in filename:
        raise FileValidationError("Filename must include a file extension.")
    ext = filename.rsplit(".", 1)[-1].strip().lower()
    if not ext:
        raise FileValidationError("Filename must include a non-empty extension.")
    return ext


def validate_upload_metadata(
    filename: str,
    size_bytes: int,
    settings: Settings,
) -> tuple[str, str]:
    """Validate filename, extension allow-list, and declared byte size."""
    safe_name = sanitize_filename(filename)
    ext = extract_extension(safe_name)

    if ext not in settings.allowed_extensions:
        raise FileValidationError(f"Unsupported file extension: .{ext}")

    if size_bytes <= 0:
        raise FileValidationError("File size must be greater than 0 bytes.")

    max_bytes = settings.max_size_bytes_for_extension(ext)
    if size_bytes > max_bytes:
        max_mb = max_bytes // (1024 * 1024)
        raise FileValidationError(
            f"File exceeds maximum allowed size of {max_mb} MB for .{ext}."
        )

    return safe_name, ext


def hash_client_ip(client_ip: str, salt: str) -> str:
    """Compute a non-reversible HMAC-SHA256 digest of the client IP address."""
    return hmac.new(
        key=salt.encode("utf-8"),
        msg=client_ip.encode("utf-8"),
        digestmod=hashlib.sha256,
    ).hexdigest()
