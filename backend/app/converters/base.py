"""Base converter interface and shared conversion result/error types."""

from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


class ConversionError(RuntimeError):
    """Raised when a conversion fails; set retryable=True for transient errors."""

    def __init__(self, message: str, *, retryable: bool = False) -> None:
        super().__init__(message)
        self.retryable = retryable


@dataclass(slots=True)
class ConversionResult:
    """Metadata returned by a successful converter run."""

    output_path: Path
    output_paths: list[Path] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


class BaseConverter(ABC):
    """Plugin interface implemented by every format converter."""

    name: str = "base"

    @abstractmethod
    def supported_pairs(self) -> set[tuple[str, str]]:
        """Return all (source_ext, target_ext) pairs supported by this converter."""

    def can_convert(self, src: str, dst: str) -> bool:
        """Return True if this converter handles (src, dst)."""
        pair = (src.lower().lstrip("."), dst.lower().lstrip("."))
        return pair in self.supported_pairs()

    @abstractmethod
    async def convert(
        self,
        input_path: Path,
        output_path: Path,
        options: dict[str, Any] | None = None,
    ) -> ConversionResult:
        """Convert input_path to output_path using optional converter settings."""
