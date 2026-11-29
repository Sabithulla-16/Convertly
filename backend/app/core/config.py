"""Application configuration loaded from environment variables."""

from functools import lru_cache
from typing import Any, Literal

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

DEFAULT_ALLOWED_EXTENSIONS: list[str] = [
    # Documents & markup
    "pdf",
    "doc",
    "docx",
    "odt",
    "rtf",
    "txt",
    "md",
    "html",
    "tex",
    "epub",
    # Spreadsheets & presentations
    "xls",
    "xlsx",
    "ods",
    "ppt",
    "pptx",
    "odp",
    # Data formats
    "csv",
    "json",
    "xml",
    "yaml",
    "yml",
    # Images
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
]


def _parse_str_list(value: Any) -> list[str]:
    """Parse a comma-separated string or list into a cleaned list of strings."""
    if isinstance(value, str):
        return [item.strip() for item in value.split(",") if item.strip()]
    if isinstance(value, list):
        return [str(item).strip() for item in value if str(item).strip()]
    raise ValueError("Expected a list of strings or a comma-separated string.")


class Settings(BaseSettings):
    """Runtime settings for the Universal File Converter & Merger API."""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    app_name: str = "Universal File Converter & Merger"
    app_version: str = "0.1.0"
    environment: Literal["development", "staging", "production"] = "development"
    debug: bool = False
    log_level: str = "INFO"

    cors_origins: list[str] = [
        "http://localhost:3000",
        "http://localhost:5173",
    ]

    max_file_size_mb: int = 50
    max_files_per_job: int = 25
    max_total_mb_per_job: int = 100
    output_zip_threshold: int = 5
    max_image_size_mb: int = 25
    max_pdf_size_mb: int = 50
    max_office_size_mb: int = 30
    max_data_size_mb: int = 20
    max_text_size_mb: int = 10
    file_ttl_hours: int = 24
    signed_url_ttl_seconds: int = 3600
    ip_hash_salt: str = "change-me-in-production"
    job_timeout_seconds: int = 120
    job_max_retries: int = 2
    job_max_attempts: int = 3
    job_retry_backoff_seconds: float = 1.0
    queue_poll_interval_seconds: float = 2.0
    max_queue_depth: int = 20
    max_memory_percent: float = 85.0
    min_free_memory_mb: int = 80
    min_free_disk_mb: int = 150
    admission_retry_after_seconds: int = 15
    supabase_timeout_seconds: float = 15.0
    supabase_retry_attempts: int = 3
    enable_image_converter: bool = True
    max_image_pixels: int = 25_000_000
    max_image_dimension: int = 10_000
    image_timeout_seconds: int = 60
    enable_pdf_toolkit: bool = True
    enable_agpl_pdf_tools: bool = False
    enable_pdf2docx: bool = True
    max_pdf_pages: int = 200
    max_pdf_dpi: int = 300
    pdf_timeout_seconds: int = 120
    enable_libreoffice: bool = True
    libreoffice_path: str = ""
    libreoffice_timeout_seconds: int = 90
    enable_pandoc: bool = True
    pandoc_timeout_seconds: int = 60
    enable_data_converter: bool = True
    max_data_rows: int = 50_000
    data_timeout_seconds: int = 60
    rate_limit_per_minute: str = "20/minute"
    rate_limit_per_day: str = "100/day"
    max_zip_uncompressed_mb: int = 150
    max_zip_ratio: float = 100.0
    subprocess_cpu_limit_seconds: int = 90
    subprocess_memory_limit_mb: int = 350
    enable_clamav: bool = False
    clamav_host: str = "127.0.0.1"
    clamav_port: int = 3310
    require_auth: bool = False
    api_keys: list[str] = []
    supabase_jwt_secret: str = ""
    enable_in_app_cleanup_scheduler: bool = False
    cleanup_interval_minutes: int = 60
    sentry_dsn: str = ""
    allowed_extensions: list[str] = DEFAULT_ALLOWED_EXTENSIONS

    # Supabase (service_role key must remain server-side only)
    supabase_url: str = ""
    supabase_service_role_key: str = ""
    supabase_uploads_bucket: str = "uploads"
    supabase_results_bucket: str = "results"

    @field_validator("cors_origins", "api_keys", mode="before")
    @classmethod
    def validate_cors_origins(cls, value: Any) -> list[str]:
        """Allow list settings to be configured as JSON array or CSV string."""
        return _parse_str_list(value)

    @field_validator("allowed_extensions", mode="before")
    @classmethod
    def validate_allowed_extensions(cls, value: Any) -> list[str]:
        """Normalize allowed file extensions to lowercase without leading dots."""
        items = _parse_str_list(value)
        return [item.lower().lstrip(".") for item in items]

    @property
    def max_file_size_bytes(self) -> int:
        """Maximum permitted upload size in bytes."""
        return self.max_file_size_mb * 1024 * 1024

    def max_size_bytes_for_extension(self, ext: str) -> int:
        """Return the per-format size limit in bytes, capped by max_file_size_mb."""
        normalized = ext.lower().lstrip(".")
        if normalized in {
            "jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "ico", "avif", "heic", "heif", "svg"
        }:
            limit_mb = self.max_image_size_mb
        elif normalized == "pdf":
            limit_mb = self.max_pdf_size_mb
        elif normalized in {"doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp"}:
            limit_mb = self.max_office_size_mb
        elif normalized in {"csv", "json", "xml", "yaml", "yml"}:
            limit_mb = self.max_data_size_mb
        elif normalized in {"txt", "md", "html", "tex", "epub", "rtf"}:
            limit_mb = self.max_text_size_mb
        else:
            limit_mb = self.max_file_size_mb
        return min(limit_mb, self.max_file_size_mb) * 1024 * 1024

    def timeout_for_source(self, ext: str) -> int:
        """Return the wall-clock timeout in seconds for a given source extension."""
        normalized = ext.lower().lstrip(".")
        if normalized in {
            "jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "ico", "avif", "heic", "heif", "svg"
        }:
            return self.image_timeout_seconds
        if normalized == "pdf":
            return self.pdf_timeout_seconds
        if normalized in {"doc", "docx", "xls", "xlsx", "ppt", "pptx", "odt", "ods", "odp"}:
            return self.libreoffice_timeout_seconds
        if normalized in {"csv", "json", "xml", "yaml", "yml"}:
            return self.data_timeout_seconds
        if normalized in {"txt", "md", "html", "tex", "epub", "rtf"}:
            return self.pandoc_timeout_seconds
        return self.job_timeout_seconds


@lru_cache
def get_settings() -> Settings:
    """Return a cached Settings instance."""
    return Settings()
