"""Supabase Storage helpers using signed URLs and range reads."""

import asyncio
from pathlib import Path
from typing import Any

import httpx

from app.core.resilience import retry_async
from supabase import Client


class StorageError(RuntimeError):
    """Raised when a Supabase Storage operation fails."""


class StorageService:
    """Wraps Supabase Storage signed URL generation, retries, and streaming I/O."""

    def __init__(
        self,
        client: Client,
        uploads_bucket: str,
        results_bucket: str,
        timeout_seconds: float = 15.0,
        retry_attempts: int = 3,
    ) -> None:
        self._client = client
        self._uploads_bucket = uploads_bucket
        self._results_bucket = results_bucket
        self._timeout_seconds = timeout_seconds
        self._retry_attempts = retry_attempts

    async def create_signed_upload_url(self, object_path: str) -> dict[str, Any]:
        """Create a one-time signed upload URL in the private uploads bucket."""
        result = await retry_async(
            lambda: asyncio.wait_for(
                asyncio.to_thread(
                    self._client.storage.from_(self._uploads_bucket).create_signed_upload_url,
                    object_path,
                ),
                timeout=self._timeout_seconds,
            ),
            attempts=self._retry_attempts,
            operation_name="storage.create_signed_upload_url",
        )
        if not isinstance(result, dict) or not (
            result.get("signed_url") or result.get("signedURL")
        ):
            raise StorageError("Failed to generate signed upload URL.")
        return {
            "signed_url": result.get("signed_url") or result.get("signedURL"),
            "token": result.get("token"),
        }

    async def create_signed_download_url(
        self,
        bucket: str,
        object_path: str,
        expires_in_seconds: int = 3600,
    ) -> str:
        """Create a time-limited signed download URL for a private bucket object."""
        result = await asyncio.to_thread(
            self._client.storage.from_(bucket).create_signed_url,
            object_path,
            expires_in_seconds,
        )
        if not isinstance(result, dict):
            raise StorageError("Failed to generate signed download URL.")
        signed_url = result.get("signedURL") or result.get("signed_url")
        if not signed_url:
            raise StorageError("Supabase did not return a signed download URL.")
        return str(signed_url)

    async def read_upload_header(self, object_path: str, max_bytes: int = 8192) -> bytes:
        """Read only the first max_bytes of an uploaded file for magic-byte checks."""
        signed_url = await self.create_signed_download_url(
            bucket=self._uploads_bucket,
            object_path=object_path,
            expires_in_seconds=120,
        )
        async with httpx.AsyncClient(timeout=15.0) as http_client:
            response = await http_client.get(
                signed_url,
                headers={"Range": f"bytes=0-{max_bytes - 1}"},
            )
        if response.status_code not in (200, 206):
            raise StorageError(
                f"Uploaded object could not be read (status {response.status_code})."
            )
        return response.content[:max_bytes]

    async def download_to_file(
        self,
        object_path: str,
        destination: Path,
        *,
        bucket: str | None = None,
        chunk_size: int = 65536,
    ) -> None:
        """Stream an object from Supabase Storage to disk without buffering in RAM."""
        target_bucket = bucket or self._uploads_bucket
        signed_url = await self.create_signed_download_url(
            bucket=target_bucket,
            object_path=object_path,
            expires_in_seconds=300,
        )
        async with httpx.AsyncClient(timeout=60.0) as http_client:
            async with http_client.stream("GET", signed_url) as response:
                if response.status_code != 200:
                    raise StorageError(
                        f"Failed to download {object_path} (status {response.status_code})."
                    )
                with destination.open("wb") as out_file:
                    async for chunk in response.aiter_bytes(chunk_size=chunk_size):
                        out_file.write(chunk)

    async def upload_from_file(
        self,
        object_path: str,
        source_path: Path,
        *,
        bucket: str | None = None,
        content_type: str = "application/octet-stream",
    ) -> None:
        """Upload a local file to Supabase Storage."""
        target_bucket = bucket or self._results_bucket

        def _upload() -> None:
            with source_path.open("rb") as fh:
                self._client.storage.from_(target_bucket).upload(
                    path=object_path,
                    file=fh,
                    file_options={"content-type": content_type, "upsert": "true"},
                )

        try:
            await asyncio.to_thread(_upload)
        except Exception as exc:
            raise StorageError(f"Failed to upload result to {object_path}: {exc}") from exc
