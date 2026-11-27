"""Server-side MIME and magic-byte validation."""

import filetype

_OLE2_MAGIC = b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1"
_ZIP_MAGIC_PREFIXES = (b"PK\x03\x04", b"PK\x05\x06", b"PK\x07\x08")

_TEXT_EXTENSIONS: frozenset[str] = frozenset(
    {"txt", "md", "html", "tex", "csv", "json", "xml", "yaml", "yml", "svg"}
)

_ZIP_CONTAINER_EXTENSIONS: frozenset[str] = frozenset(
    {"docx", "xlsx", "pptx", "odt", "ods", "odp", "epub"}
)

_OLE2_EXTENSIONS: frozenset[str] = frozenset({"doc", "xls", "ppt"})

_EXPECTED_MIMES: dict[str, set[str]] = {
    "pdf": {"application/pdf"},
    "rtf": {"application/rtf", "text/rtf"},
    "jpg": {"image/jpeg"},
    "jpeg": {"image/jpeg"},
    "png": {"image/png"},
    "webp": {"image/webp"},
    "gif": {"image/gif"},
    "bmp": {"image/bmp", "image/x-ms-bmp"},
    "tiff": {"image/tiff"},
    "ico": {"image/x-icon", "image/vnd.microsoft.icon"},
    "avif": {"image/avif"},
    "heic": {"image/heic", "image/heif"},
    "heif": {"image/heif", "image/heic"},
}


class MimeValidationError(ValueError):
    """Raised when file header bytes do not match the declared file extension."""


def _is_probable_text(sample: bytes) -> bool:
    """Return True if the byte sample appears to be valid UTF-8/UTF-16 text."""
    if not sample:
        return False
    if b"\x00" in sample and not sample.startswith((b"\xff\xfe", b"\xfe\xff")):
        return False
    for encoding in ("utf-8", "utf-16"):
        try:
            sample.decode(encoding)
            return True
        except UnicodeDecodeError:
            continue
    return False


def validate_magic_bytes(header_bytes: bytes, declared_ext: str) -> str:
    """Verify that header_bytes match the declared extension and return detected MIME."""
    ext = declared_ext.lower().lstrip(".")
    if not header_bytes:
        raise MimeValidationError("Uploaded file is empty.")

    kind = filetype.guess(header_bytes)

    if ext in _TEXT_EXTENSIONS:
        if kind is not None:
            raise MimeValidationError(
                f"File content ({kind.mime}) does not match text format .{ext}."
            )
        if not _is_probable_text(header_bytes):
            raise MimeValidationError(
                f"File content is not valid text for .{ext}."
            )
        return "text/plain"

    if ext in _ZIP_CONTAINER_EXTENSIONS:
        if any(header_bytes.startswith(prefix) for prefix in _ZIP_MAGIC_PREFIXES):
            return "application/zip"
        detected = kind.mime if kind else "unknown"
        raise MimeValidationError(
            f"File content ({detected}) is not a valid ZIP-based .{ext} document."
        )

    if ext in _OLE2_EXTENSIONS:
        if header_bytes.startswith(_OLE2_MAGIC):
            return "application/x-ole-storage"
        detected = kind.mime if kind else "unknown"
        raise MimeValidationError(
            f"File content ({detected}) is not a valid legacy Office .{ext} document."
        )

    if ext == "rtf":
        if header_bytes.lstrip().startswith(b"{\\rtf"):
            return "application/rtf"
        raise MimeValidationError("File content is not a valid RTF document.")

    expected_mimes = _EXPECTED_MIMES.get(ext)
    if expected_mimes is not None:
        if kind is None or kind.mime not in expected_mimes:
            detected = kind.mime if kind else "unknown"
            raise MimeValidationError(
                f"File content ({detected}) does not match declared .{ext} format."
            )
        return kind.mime

    if kind is not None:
        return kind.mime
    raise MimeValidationError(f"Unable to verify file signature for .{ext}.")
