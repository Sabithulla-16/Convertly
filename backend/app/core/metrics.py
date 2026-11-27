"""Lightweight in-process observability metrics for job counts and durations."""

from collections import Counter
from dataclasses import dataclass, field


@dataclass
class JobMetrics:
    """Tracks job status transitions and conversion durations in memory."""

    status_counts: Counter[str] = field(default_factory=Counter)
    total_duration_seconds: float = 0.0
    duration_samples: int = 0
    max_duration_seconds: float = 0.0

    def increment_status(self, status: str) -> None:
        """Increment the counter for a job status."""
        self.status_counts[status] += 1

    def record_duration(self, seconds: float) -> None:
        """Record a completed or failed conversion duration in seconds."""
        self.total_duration_seconds += max(0.0, seconds)
        self.duration_samples += 1
        if seconds > self.max_duration_seconds:
            self.max_duration_seconds = seconds

    def snapshot(self) -> dict[str, object]:
        """Return a JSON-serializable metrics summary."""
        avg_ms = (
            (self.total_duration_seconds / self.duration_samples) * 1000
            if self.duration_samples
            else 0.0
        )
        return {
            "jobs_by_status": dict(self.status_counts),
            "completed_samples": self.duration_samples,
            "avg_duration_ms": round(avg_ms, 2),
            "max_duration_ms": round(self.max_duration_seconds * 1000, 2),
        }


metrics = JobMetrics()
