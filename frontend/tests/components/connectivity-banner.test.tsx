import { fireEvent, render, screen } from '@testing-library/react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ConnectivityBanner } from '@/components/connectivity-banner';
import * as serverStatusHook from '@/hooks/use-server-status';

describe('ConnectivityBanner', () => {
  beforeEach(() => {
    vi.restoreAllMocks();
  });

  it('renders nothing when online and ready', () => {
    vi.spyOn(serverStatusHook, 'useServerStatus').mockReturnValue({
      status: 'ready',
      isOnline: true,
      elapsedSeconds: 0,
      retry: vi.fn(),
    });

    const { container } = render(<ConnectivityBanner />);
    expect(container.firstChild).toBeNull();
  });

  it('renders calm waking banner with elapsed time', () => {
    vi.spyOn(serverStatusHook, 'useServerStatus').mockReturnValue({
      status: 'waking',
      isOnline: true,
      elapsedSeconds: 14,
      retry: vi.fn(),
    });

    render(<ConnectivityBanner />);
    expect(screen.getByRole('status')).toHaveTextContent(
      'Waking up the server, this can take up to a minute',
    );
    expect(screen.getByText('Elapsed: 14s')).toBeInTheDocument();
  });

  it('renders unreachable banner with Retry button and no raw error', () => {
    const retry = vi.fn();
    vi.spyOn(serverStatusHook, 'useServerStatus').mockReturnValue({
      status: 'unreachable',
      isOnline: true,
      elapsedSeconds: 75,
      retry,
    });

    render(<ConnectivityBanner />);
    const alert = screen.getByRole('alert');
    expect(alert).toHaveTextContent(/temporarily unreachable/i);
    expect(alert.textContent).not.toMatch(/ECONNREFUSED|TypeError|fetch failed/i);

    fireEvent.click(screen.getByRole('button', { name: /retry/i }));
    expect(retry).toHaveBeenCalledTimes(1);
  });

  it('renders offline banner when navigator is offline', () => {
    vi.spyOn(serverStatusHook, 'useServerStatus').mockReturnValue({
      status: 'waking',
      isOnline: false,
      elapsedSeconds: 0,
      retry: vi.fn(),
    });

    render(<ConnectivityBanner />);
    expect(screen.getByRole('status')).toHaveTextContent(/you are offline/i);
  });
});
