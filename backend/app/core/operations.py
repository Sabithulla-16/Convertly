"""Operation registry, typed option models, pre-queue validation, and error code mapping."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, ValidationError, field_validator

from app.core.config import Settings


class ErrorCode:
    """Standard machine-readable error codes returned by the API."""

    PASSWORD_REQUIRED = "PASSWORD_REQUIRED"
    WRONG_PASSWORD = "WRONG_PASSWORD"
    CORRUPT_FILE = "CORRUPT_FILE"
    UNSUPPORTED_FORMAT = "UNSUPPORTED_FORMAT"
    INVALID_PAGE_RANGE = "INVALID_PAGE_RANGE"
    TOO_MANY_FILES = "TOO_MANY_FILES"
    TOTAL_SIZE_EXCEEDED = "TOTAL_SIZE_EXCEEDED"
    FILE_TOO_LARGE = "FILE_TOO_LARGE"
    SERVER_BUSY = "SERVER_BUSY"
    CONVERSION_TIMEOUT = "CONVERSION_TIMEOUT"
    OUT_OF_MEMORY = "OUT_OF_MEMORY"
    JOB_INTERRUPTED = "JOB_INTERRUPTED"
    VALIDATION_ERROR = "VALIDATION_ERROR"
    CONVERSION_FAILED = "CONVERSION_FAILED"


BEST_EFFORT_PAIRS: frozenset[tuple[str, str]] = frozenset(
    {("pdf", "docx"), ("pptx", "docx")}
)


class OptionValidationError(ValueError):
    """Raised when pre-queue operation options fail validation."""

    def __init__(self, code: str, message: str, field: str | None = None) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.field = field


def validate_page_range_syntax(spec: str) -> str:
    """Validate 1-based page range syntax like '1-3, 5, 8-10' without needing total_pages."""
    trimmed = spec.strip()
    if not trimmed:
        raise ValueError("Page range must not be empty.")
    for raw_token in trimmed.split(","):
        token = raw_token.strip()
        if not token:
            raise ValueError("Remove extra commas in page range.")
        if "-" in token:
            parts = token.split("-")
            if len(parts) != 2 or not parts[0].strip() or not parts[1].strip():
                raise ValueError(f"Invalid page range '{token}'. Use start-end (e.g. 1-3).")
            try:
                start = int(parts[0].strip())
                end = int(parts[1].strip())
            except ValueError as exc:
                raise ValueError(f"Invalid numbers in range '{token}'.") from exc
            if start < 1:
                raise ValueError("Page numbers must start at 1 or higher.")
            if end < start:
                raise ValueError(f"Range '{token}' is backwards ({start} > {end}).")
        else:
            try:
                page = int(token)
            except ValueError as exc:
                raise ValueError(f"'{token}' is not a valid page number.") from exc
            if page < 1:
                raise ValueError("Page numbers must start at 1 or higher.")
    return trimmed


class _BaseOptions(BaseModel):
    model_config = ConfigDict(extra="allow")


class MergePdfOptions(_BaseOptions):
    action: Literal["merge"] = "merge"


class SplitPdfOptions(_BaseOptions):
    action: Literal["split"] = "split"
    ranges: list[str] | None = None

    @field_validator("ranges")
    @classmethod
    def check_ranges(cls, value: list[str] | None) -> list[str] | None:
        if value is None:
            return None
        if not value:
            raise ValueError("ranges must not be an empty list.")
        return [validate_page_range_syntax(str(r)) for r in value]


class ExtractPagesOptions(_BaseOptions):
    action: Literal["extract"] = "extract"
    pages: str = Field(..., min_length=1)

    @field_validator("pages")
    @classmethod
    def check_pages(cls, value: str) -> str:
        return validate_page_range_syntax(value)


class RotatePdfOptions(_BaseOptions):
    action: Literal["rotate"] = "rotate"
    angle: Literal[90, 180, 270] = 90
    pages: str | None = None

    @field_validator("pages")
    @classmethod
    def check_pages(cls, value: str | None) -> str | None:
        if value is None or not value.strip():
            return None
        return validate_page_range_syntax(value)


class CompressPdfOptions(_BaseOptions):
    action: Literal["compress"] = "compress"
    preset: Literal["screen", "ebook", "printer", "prepress"] = "ebook"


class ProtectPdfOptions(_BaseOptions):
    action: Literal["protect"] = "protect"
    password: str = Field(..., min_length=1, max_length=256)


class UnlockPdfOptions(_BaseOptions):
    action: Literal["unlock"] = "unlock"
    password: str = Field(..., min_length=1, max_length=256)


class PdfToImagesOptions(_BaseOptions):
    action: Literal["images"] = "images"
    image_format: Literal["jpg", "jpeg", "png", "webp"] = "png"
    dpi: int = Field(default=150, ge=36, le=300)


class ImageTransformOptions(_BaseOptions):
    quality: int | None = Field(default=None, ge=1, le=100)
    width: int | None = Field(default=None, ge=1, le=10_000)
    height: int | None = Field(default=None, ge=1, le=10_000)
    keep_aspect: bool = True
    rotate: Literal[0, 90, 180, 270] = 0
    strip_metadata: bool = False
    compress: bool = False


@dataclass(frozen=True)
class OperationSpec:
    id: str
    name: str
    description: str
    category: str
    input_kind: Literal["single", "multiple"]
    min_files: int
    max_files: int
    accepted_extensions: tuple[str, ...]
    source_format: str
    target_format: str
    output_kind: Literal["single", "multiple", "zip"]
    action: str | None
    options_model: type[BaseModel]
    options_schema: tuple[dict[str, Any], ...]


_IMAGE_EXTENSIONS: tuple[str, ...] = (
    "jpg",
    "jpeg",
    "png",
    "webp",
    "gif",
    "bmp",
    "tiff",
    "ico",
    "avif",
    "heic",
    "heif",
    "svg",
)


OPERATION_REGISTRY: tuple[OperationSpec, ...] = (
    OperationSpec(
        id="merge_pdf",
        name="Merge PDF",
        description="Combine two or more PDF files in order",
        category="pdf",
        input_kind="multiple",
        min_files=2,
        max_files=20,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="merge",
        options_model=MergePdfOptions,
        options_schema=(),
    ),
    OperationSpec(
        id="split_pdf",
        name="Split PDF",
        description="Split a PDF by page ranges or every page",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="zip",
        output_kind="zip",
        action="split",
        options_model=SplitPdfOptions,
        options_schema=(
            {
                "key": "ranges",
                "label": "Page ranges (optional)",
                "type": "page_range_list",
                "required": False,
            },
        ),
    ),
    OperationSpec(
        id="extract_pages",
        name="Extract Pages",
        description="Extract specific pages into a new PDF",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="extract",
        options_model=ExtractPagesOptions,
        options_schema=(
            {
                "key": "pages",
                "label": "Pages to extract",
                "type": "page_range",
                "required": True,
            },
        ),
    ),
    OperationSpec(
        id="rotate_pdf",
        name="Rotate PDF",
        description="Rotate all or selected PDF pages",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="rotate",
        options_model=RotatePdfOptions,
        options_schema=(
            {
                "key": "angle",
                "label": "Rotation angle",
                "type": "choice",
                "default": 90,
                "choices": [90, 180, 270],
                "required": True,
            },
            {
                "key": "pages",
                "label": "Pages (optional)",
                "type": "page_range",
                "required": False,
            },
        ),
    ),
    OperationSpec(
        id="compress_pdf",
        name="Compress PDF",
        description="Reduce PDF file size",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="compress",
        options_model=CompressPdfOptions,
        options_schema=(
            {
                "key": "preset",
                "label": "Compression preset",
                "type": "choice",
                "default": "ebook",
                "choices": ["screen", "ebook", "printer"],
                "required": False,
            },
        ),
    ),
    OperationSpec(
        id="protect_pdf",
        name="Protect PDF",
        description="Add password encryption to a PDF",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="protect",
        options_model=ProtectPdfOptions,
        options_schema=(
            {
                "key": "password",
                "label": "Password",
                "type": "password",
                "required": True,
            },
        ),
    ),
    OperationSpec(
        id="unlock_pdf",
        name="Unlock PDF",
        description="Remove password protection from a PDF",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="pdf",
        output_kind="single",
        action="unlock",
        options_model=UnlockPdfOptions,
        options_schema=(
            {
                "key": "password",
                "label": "Current password",
                "type": "password",
                "required": True,
            },
        ),
    ),
    OperationSpec(
        id="pdf_to_text",
        name="PDF to Text",
        description="Extract plain text from PDF pages",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="txt",
        output_kind="single",
        action=None,
        options_model=_BaseOptions,
        options_schema=(),
    ),
    OperationSpec(
        id="pdf_to_images",
        name="PDF to Images",
        description="Render PDF pages as JPG or PNG images",
        category="pdf",
        input_kind="single",
        min_files=1,
        max_files=1,
        accepted_extensions=("pdf",),
        source_format="pdf",
        target_format="zip",
        output_kind="zip",
        action="images",
        options_model=PdfToImagesOptions,
        options_schema=(
            {
                "key": "image_format",
                "label": "Image format",
                "type": "choice",
                "default": "png",
                "choices": ["png", "jpg", "webp"],
                "required": False,
            },
            {
                "key": "dpi",
                "label": "Resolution (DPI)",
                "type": "integer",
                "default": 150,
                "min": 36,
                "max": 300,
                "required": False,
            },
        ),
    ),
    OperationSpec(
        id="images_to_pdf",
        name="Images to PDF",
        description="Combine one or more images into a PDF",
        category="image",
        input_kind="multiple",
        min_files=1,
        max_files=25,
        accepted_extensions=_IMAGE_EXTENSIONS,
        source_format="png",
        target_format="pdf",
        output_kind="single",
        action=None,
        options_model=ImageTransformOptions,
        options_schema=(
            {
                "key": "rotate",
                "label": "Rotate",
                "type": "choice",
                "default": 0,
                "choices": [0, 90, 180, 270],
                "required": False,
            },
        ),
    ),
)

_ACTION_MODEL_MAP: dict[str, type[BaseModel]] = {
    "merge": MergePdfOptions,
    "split": SplitPdfOptions,
    "extract": ExtractPagesOptions,
    "rotate": RotatePdfOptions,
    "compress": CompressPdfOptions,
    "protect": ProtectPdfOptions,
    "unlock": UnlockPdfOptions,
    "images": PdfToImagesOptions,
}

_IMAGE_TARGETS = frozenset(
    {"jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "ico", "avif", "heic", "heif"}
)


def validate_job_options(
    *,
    source_format: str,
    target_format: str,
    options: dict[str, Any],
    settings: Settings,
) -> dict[str, Any]:
    """Validate operation/image options before queuing and return normalized options."""
    cleaned = dict(options)
    action = str(cleaned.get("action", "")).lower().strip()

    model_cls: type[BaseModel] | None = None
    if action in _ACTION_MODEL_MAP:
        model_cls = _ACTION_MODEL_MAP[action]
    elif target_format == "zip" and source_format == "pdf":
        model_cls = SplitPdfOptions
    elif target_format in _IMAGE_TARGETS or (
        source_format in _IMAGE_EXTENSIONS and target_format == "pdf"
    ):
        model_cls = ImageTransformOptions

    if model_cls is None:
        return cleaned

    try:
        parsed = model_cls.model_validate(cleaned)
    except ValidationError as exc:
        first = exc.errors()[0]
        loc = ".".join(str(x) for x in first.get("loc", ())) or None
        msg = first.get("msg", "Invalid option value.")
        code = ErrorCode.VALIDATION_ERROR
        if loc in {"pages", "ranges"}:
            code = ErrorCode.INVALID_PAGE_RANGE
        elif loc == "password":
            code = ErrorCode.PASSWORD_REQUIRED
        raise OptionValidationError(code=code, message=msg, field=loc) from exc

    normalized = parsed.model_dump(exclude_none=True)
    # Preserve extra keys (like return_individual) while keeping typed defaults clean
    if "dpi" in normalized and int(normalized["dpi"]) > settings.max_pdf_dpi:
        raise OptionValidationError(
            code=ErrorCode.VALIDATION_ERROR,
            message=f"DPI must be at most {settings.max_pdf_dpi}.",
            field="dpi",
        )
    return normalized


def map_exception_to_error_code(message: str) -> tuple[str, str]:
    """Map converter/runner exception messages to standard (code, friendly_message)."""
    lower = message.lower()
    if "server restarted" in lower or "job_interrupted" in lower:
        return ErrorCode.JOB_INTERRUPTED, "The server restarted. Please try again."
    if "incorrect pdf password" in lower or "wrong password" in lower:
        return ErrorCode.WRONG_PASSWORD, "Incorrect PDF password."
    if "password is required" in lower:
        return ErrorCode.PASSWORD_REQUIRED, "A password is required for this PDF."
    if "password" in lower or "encrypt" in lower:
        return ErrorCode.WRONG_PASSWORD, message
    if "out of bounds" in lower or "page range" in lower or "invalid page" in lower:
        return ErrorCode.INVALID_PAGE_RANGE, message
    if "timed out" in lower or "timeout" in lower:
        return ErrorCode.CONVERSION_TIMEOUT, message
    if "memory" in lower or "oom" in lower or "exceeded memory" in lower:
        return ErrorCode.OUT_OF_MEMORY, message
    if (
        "corrupt" in lower
        or "damaged" in lower
        or "unrecognized" in lower
        or "failed to parse" in lower
    ):
        return ErrorCode.CORRUPT_FILE, message
    if "exceeds" in lower and ("limit" in lower or "size" in lower or "mb" in lower):
        return ErrorCode.FILE_TOO_LARGE, message
    if "unsupported" in lower or "no converter available" in lower:
        return ErrorCode.UNSUPPORTED_FORMAT, message
    return ErrorCode.CONVERSION_FAILED, message
