"""Health check response schema."""

from pydantic import BaseModel


class HealthResponse(BaseModel):
    """Schema returned by the /health endpoint."""

    status: str
    app_name: str
    version: str
    environment: str
    max_file_size_mb: int
    file_ttl_hours: int
