"""Unit tests for filename sanitisation, size limits, IP hashing, and MIME checks."""

import pytest

from app.core.config import Settings
from app.utils.file_validation import (
    FileValidationError,
    hash_client_ip,
    sanitize_filename,
    validate_upload_metadata,
)
from app.utils.mime_detection import MimeValidationError, validate_magic_bytes


def test_sanitize_filename_strips_paths_and_unsafe_chars() -> None:
    """Path prefixes are stripped and unsafe characters replaced."""
    assert sanitize_filename("folder/my report (1).pdf") == "my_report_1_.pdf"


def test_sanitize_filename_rejects_traversal() -> None:
    """Explicit path traversal attempts raise FileValidationError."""
    with pytest.raises(FileValidationError):
        sanitize_filename("../secret.pdf")


def test_validate_upload_metadata_enforces_size_and_extension() -> None:
    """Files over MAX_FILE_SIZE_MB or with disallowed extensions are rejected."""
    settings = Settings(_env_file=None, max_file_size_mb=10, allowed_extensions=["pdf"])

    safe_name, ext = validate_upload_metadata("doc.PDF", 1024, settings)
    assert safe_name == "doc.PDF"
    assert ext == "pdf"

    with pytest.raises(FileValidationError):
        validate_upload_metadata("script.exe", 1024, settings)

    with pytest.raises(FileValidationError):
        validate_upload_metadata("huge.pdf", 11 * 1024 * 1024, settings)


def test_hash_client_ip_is_deterministic_and_non_reversible() -> None:
    """Client IP hashing produces a 64-char hex digest without leaking the IP."""
    digest1 = hash_client_ip("203.0.113.10", "salt-a")
    digest2 = hash_client_ip("203.0.113.10", "salt-a")
    digest3 = hash_client_ip("203.0.113.10", "salt-b")

    assert digest1 == digest2
    assert digest1 != digest3
    assert len(digest1) == 64
    assert "203.0.113.10" not in digest1


def test_validate_magic_bytes_accepts_valid_signatures() -> None:
    """Valid PDF, PNG, DOCX (ZIP), and CSV headers pass magic-byte validation."""
    assert validate_magic_bytes(b"%PDF-1.7\n...", "pdf") == "application/pdf"
    assert (
        validate_magic_bytes(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR", "png")
        == "image/png"
    )
    assert validate_magic_bytes(b"PK\x03\x04\x14\x00", "docx") == "application/zip"
    assert validate_magic_bytes(b"col1,col2\n1,2\n", "csv") == "text/plain"


def test_validate_magic_bytes_rejects_spoofed_extension() -> None:
    """A PDF disguised as .png or .csv is rejected."""
    with pytest.raises(MimeValidationError):
        validate_magic_bytes(b"%PDF-1.7\n...", "png")

    with pytest.raises(MimeValidationError):
        validate_magic_bytes(b"%PDF-1.7\n...", "csv")
