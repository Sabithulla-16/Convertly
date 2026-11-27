import { act, renderHook, waitFor } from '@testing-library/react';
import { http, HttpResponse } from 'msw';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { computeBackoffWithJitter, useServerStatus } from '@/hooks/use-server-status';
import { server } from '@/tests/mocks/server';

const API_URL = 'http://localhost:8000';

describe('computeBackoffWithJitter', () => {
  it('stays within +/-20% of exponential delay capped at maxDelayMs', () => {
    for (let i = 0; i < 20; i++) {
      const d0 = computeBackoffWithJitter(0, 1000, 8000);
      expect(d0).toBeGreaterThanOrEqual(800);
      expect(d0).toBeLessThanOrEqual(1200);

      const capped = computeBackoffWithJitter(10, 1000, 8000);
      expect(capped).toBeGreaterThanOrEqual(6400);
      expect(capped).toBeLessThanOrEqual(9600);
    }
  });
});

describe('useServerStatus', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('stays ready when /health succeeds immediately', async () => {
    const { result } = renderHook(() => useServerStatus());

    await waitFor(() => {
      expect(result.current.status).toBe('ready');
    });
    expect(result.current.isOnline).toBe(true);
    expect(result.current.elapsedSeconds).toBe(0);
  });

  it('enters waking on failure and recovers to ready on retry', async () => {
    let calls = 0;
    server.use(
      http.get(`${API_URL}/health`, () => {
        calls += 1;
        if (calls === 1) {
          return HttpResponse.json({ code: 'UNAVAILABLE', message: 'Starting' }, { status: 503 });
        }
        return HttpResponse.json({ status: 'ok' });
      }),
    );

    const { result } = renderHook(() =>
      useServerStatus({ baseDelayMs: 150, maxDelayMs: 200, maxWakingMs: 5000 }),
    );

    await waitFor(() => {
      expect(result.current.status).toBe('waking');
    });

    await waitFor(() => {
      expect(result.current.status).toBe('ready');
    });
    expect(calls).toBeGreaterThanOrEqual(2);
  });

  it('transitions to unreachable after maxWakingMs and recovers via retry()', async () => {
    let fail = true;
    server.use(
      http.get(`${API_URL}/health`, () => {
        if (fail) {
          return HttpResponse.json({ code: 'DOWN', message: 'Down' }, { status: 503 });
        }
        return HttpResponse.json({ status: 'ok' });
      }),
    );

    const { result } = renderHook(() =>
      useServerStatus({ baseDelayMs: 20, maxDelayMs: 30, maxWakingMs: 60 }),
    );

    await waitFor(() => {
      expect(result.current.status).toBe('unreachable');
    });

    fail = false;
    act(() => {
      result.current.retry();
    });

    await waitFor(() => {
      expect(result.current.status).toBe('ready');
    });
  });

  it('detects offline state and auto-resumes when back online', async () => {
    const onLineSpy = vi.spyOn(navigator, 'onLine', 'get').mockReturnValue(true);

    const { result } = renderHook(() => useServerStatus());

    await waitFor(() => {
      expect(result.current.status).toBe('ready');
    });

    act(() => {
      onLineSpy.mockReturnValue(false);
      window.dispatchEvent(new Event('offline'));
    });

    expect(result.current.isOnline).toBe(false);

    act(() => {
      onLineSpy.mockReturnValue(true);
      window.dispatchEvent(new Event('online'));
    });

    await waitFor(() => {
      expect(result.current.isOnline).toBe(true);
      expect(result.current.status).toBe('ready');
    });
  });
});
