"""Supabase client initialization (server-side service_role only)."""

from functools import lru_cache

from app.core.config import Settings
from supabase import Client, create_client


class SupabaseConfigError(RuntimeError):
    """Raised when required Supabase credentials are missing."""


@lru_cache
def _cached_client(url: str, service_role_key: str) -> Client:
    """Cache a single Supabase client per (url, key) pair."""
    return create_client(url, service_role_key)


def get_supabase_client(settings: Settings) -> Client:
    """Return a Supabase client authenticated with the server-side service_role key."""
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise SupabaseConfigError(
            "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured."
        )
    return _cached_client(settings.supabase_url, settings.supabase_service_role_key)
