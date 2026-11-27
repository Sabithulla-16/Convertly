"""Concurrent load-test script to verify the API stays responsive under load.

Usage (inside backend/ with venv activated):
    python -m scripts.load_test --url http://127.0.0.1:8000 --concurrency 15 --requests 60
"""

from __future__ import annotations

import argparse
import asyncio
import time
from collections import Counter

import httpx


async def _worker(
    client: httpx.AsyncClient,
    url: str,
    count: int,
    results: Counter[int],
) -> None:
    for _ in range(count):
        try:
            resp = await client.get(f"{url}/health")
            results[resp.status_code] += 1
        except Exception:
            results[0] += 1


async def run_load_test(url: str, concurrency: int, total_requests: int) -> int:
    """Send concurrent requests and print status distribution and throughput."""
    results: Counter[int] = Counter()
    per_worker = max(1, total_requests // concurrency)
    started = time.perf_counter()

    async with httpx.AsyncClient(timeout=15.0) as client:
        tasks = [
            asyncio.create_task(_worker(client, url.rstrip("/"), per_worker, results))
            for _ in range(concurrency)
        ]
        await asyncio.gather(*tasks)

    elapsed = time.perf_counter() - started
    total = sum(results.values())
    print(f"Completed {total} requests in {elapsed:.2f}s ({total / max(elapsed, 0.01):.1f} req/s)")
    print(f"Status counts: {dict(results)}")
    return 0 if results.get(0, 0) == 0 else 1


def main() -> int:
    """CLI entrypoint for load testing."""
    parser = argparse.ArgumentParser(description="Concurrent API load test")
    parser.add_argument("--url", default="http://127.0.0.1:8000")
    parser.add_argument("--concurrency", type=int, default=15)
    parser.add_argument("--requests", type=int, default=60)
    args = parser.parse_args()
    return asyncio.run(run_load_test(args.url, args.concurrency, args.requests))


if __name__ == "__main__":
    raise SystemExit(main())
