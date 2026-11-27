"""Keep-alive script to prevent Supabase free-tier 7-day inactivity pause.

Run via GitHub Actions or an external scheduler every 3-4 days (do NOT ping
Render every few minutes to artificially bypass Render's 15-minute idle sleep).

Usage:
    BACKEND_HEALTH_URL="https://your-app.onrender.com/health/db" python -m scripts.keep_alive
"""

import os
import sys

import httpx


def main() -> int:
    """Ping the /health/db endpoint and exit non-zero on failure."""
    url = os.getenv("BACKEND_HEALTH_URL", "http://localhost:8000/health/db")
    try:
        resp = httpx.get(url, timeout=30.0)
        resp.raise_for_status()
        print(f"Keep-alive OK ({resp.status_code}): {resp.text}")
        return 0
    except Exception as exc:
        print(f"Keep-alive failed for {url}: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
