"""24-hour expiration cleanup service using Supabase Storage API and Postgres."""

import asyncio
import logging
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from typing import Any

from app.schemas.jobs import JobStatus
from supabase import Client

logger = logging.getLogger(__name__)


@dataclass(slots=True)
class CleanupReport:
    """Summary of expired jobs and deleted storage objects."""

    expired_jobs_marked: int = 0
    upload_files_deleted: int = 0
    result_files_deleted: int = 0
    orphan_files_deleted: int = 0


def _parse_iso_datetime(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        normalized = value.replace("Z", "+00:00")
        dt = datetime.fromisoformat(normalized)
        return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
    except ValueError:
        return None


class CleanupService:
    """Deletes expired files via Supabase Storage API and marks expired jobs."""

    def __init__(
        self,
        client: Client,
        uploads_bucket: str,
        results_bucket: str,
        ttl_hours: int = 24,
    ) -> None:
        self._client = client
        self._uploads_bucket = uploads_bucket
        self._results_bucket = results_bucket
        self._ttl_hours = ttl_hours

    async def run_cleanup(self, batch_size: int = 100) -> CleanupReport:
        """Expire old jobs, remove their storage objects, and purge orphan files."""
        report = CleanupReport()
        now = datetime.now(timezone.utc)
        now_iso = now.isoformat()

        expired_resp = await asyncio.to_thread(
            lambda: self._client.table("jobs")
            .select("id,input_path,input_paths,output_path,outputs")
            .neq("status", JobStatus.EXPIRED.value)
            .lte("expires_at", now_iso)
            .limit(batch_size)
            .execute()
        )
        expired_rows: list[dict[str, Any]] = expired_resp.data or []

        if expired_rows:
            upload_paths_set: set[str] = set()
            result_paths_set: set[str] = set()
            for r in expired_rows:
                if r.get("input_path"):
                    upload_paths_set.add(str(r["input_path"]))
                if isinstance(r.get("input_paths"), list):
                    for p in r["input_paths"]:
                        if p:
                            upload_paths_set.add(str(p))
                if r.get("output_path"):
                    result_paths_set.add(str(r["output_path"]))
                if isinstance(r.get("outputs"), list):
                    for out in r["outputs"]:
                        if isinstance(out, dict) and out.get("path"):
                            result_paths_set.add(str(out["path"]))

            upload_paths = sorted(upload_paths_set)
            result_paths = sorted(result_paths_set)
            job_ids = [r["id"] for r in expired_rows if r.get("id")]

            if upload_paths:
                await self._remove_objects(self._uploads_bucket, upload_paths)
                report.upload_files_deleted += len(upload_paths)

            if result_paths:
                await self._remove_objects(self._results_bucket, result_paths)
                report.result_files_deleted += len(result_paths)

            if job_ids:
                await asyncio.to_thread(
                    lambda: self._client.table("jobs")
                    .update({"status": JobStatus.EXPIRED.value})
                    .in_("id", job_ids)
                    .execute()
                )
                report.expired_jobs_marked += len(job_ids)

        report.orphan_files_deleted = await self._purge_orphan_files(now)
        logger.info(
            "Cleanup complete: expired_jobs=%d uploads_deleted=%d "
            "results_deleted=%d orphans_deleted=%d",
            report.expired_jobs_marked,
            report.upload_files_deleted,
            report.result_files_deleted,
            report.orphan_files_deleted,
        )
        return report

    async def _remove_objects(self, bucket: str, paths: list[str]) -> None:
        """Remove objects using the Supabase Storage API (never raw SQL)."""
        if not paths:
            return
        await asyncio.to_thread(lambda: self._client.storage.from_(bucket).remove(paths))

    async def _list_all_objects(self, bucket: str, prefix: str = "") -> list[dict[str, Any]]:
        """Recursively list objects in a Supabase Storage bucket."""
        items = await asyncio.to_thread(
            lambda: self._client.storage.from_(bucket).list(prefix) or []
        )
        results: list[dict[str, Any]] = []
        for item in items:
            name = item.get("name", "")
            if not name:
                continue
            full_path = f"{prefix}/{name}".lstrip("/") if prefix else name
            if item.get("id") is None:
                # Folder entry in Supabase Storage list()
                results.extend(await self._list_all_objects(bucket, full_path))
            else:
                results.append(
                    {
                        "path": full_path,
                        "created_at": item.get("created_at") or item.get("updated_at"),
                    }
                )
        return results

    async def _purge_orphan_files(self, now: datetime) -> int:
        """Delete bucket files older than ttl_hours not referenced by active jobs."""
        active_resp = await asyncio.to_thread(
            lambda: self._client.table("jobs")
            .select("input_path,output_path")
            .neq("status", JobStatus.EXPIRED.value)
            .execute()
        )
        active_rows: list[dict[str, Any]] = active_resp.data or []
        active_uploads = {r["input_path"] for r in active_rows if r.get("input_path")}
        active_results = {r["output_path"] for r in active_rows if r.get("output_path")}

        cutoff = now - timedelta(hours=self._ttl_hours)
        deleted_count = 0

        for bucket, active_set in (
            (self._uploads_bucket, active_uploads),
            (self._results_bucket, active_results),
        ):
            objects = await self._list_all_objects(bucket)
            orphan_paths: list[str] = []
            for obj in objects:
                if obj["path"] in active_set:
                    continue
                created_at = _parse_iso_datetime(obj.get("created_at"))
                if created_at is not None and created_at <= cutoff:
                    orphan_paths.append(obj["path"])

            if orphan_paths:
                await self._remove_objects(bucket, orphan_paths)
                deleted_count += len(orphan_paths)

        return deleted_count
