import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import axe from 'axe-core';
import { http, HttpResponse } from 'msw';
import type { ReactNode } from 'react';
import { describe, expect, it } from 'vitest';
import { ToolsGrid } from '@/features/tools/components/tools-grid';
import { server } from '@/tests/mocks/server';

const API_URL = 'http://localhost:8000';

function renderWithQuery(ui: ReactNode) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false, retryDelay: 0 } },
  });
  return render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>);
}

describe('ToolsGrid', () => {
  it('filters by search query and resets via Browse all tools', async () => {
    renderWithQuery(<ToolsGrid />);

    await waitFor(() => {
      expect(screen.getByText('PPT to PDF')).toBeInTheDocument();
    });

    const search = screen.getByLabelText('Search tools');
    fireEvent.change(search, { target: { value: 'heic' } });

    expect(screen.getByText('HEIC to JPG')).toBeInTheDocument();
    expect(screen.queryByText('Merge PDF')).not.toBeInTheDocument();

    fireEvent.change(search, { target: { value: 'zzzz-no-match' } });
    expect(screen.getByText(/no tools match/i)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: 'Browse all tools' }));
    expect(screen.getByText('Merge PDF')).toBeInTheDocument();
  });

  it('filters by category tab and supports ArrowRight keyboard navigation', async () => {
    renderWithQuery(<ToolsGrid />);

    await waitFor(() => {
      expect(screen.getByText('PPT to PDF')).toBeInTheDocument();
    });

    const allTab = screen.getByRole('tab', { name: 'All' });
    allTab.focus();
    fireEvent.keyDown(allTab, { key: 'ArrowRight' });

    const docsTab = screen.getByRole('tab', { name: 'Documents' });
    expect(docsTab).toHaveAttribute('aria-selected', 'true');
    expect(docsTab).toHaveFocus();
    expect(screen.getByText('DOC / DOCX to PDF')).toBeInTheDocument();
    expect(screen.queryByText('HEIC to JPG')).not.toBeInTheDocument();
  });

  it('renders skeleton cards while /formats is loading', () => {
    server.use(
      http.get(`${API_URL}/formats`, async () => {
        await new Promise((resolve) => setTimeout(resolve, 150));
        return HttpResponse.json([]);
      }),
    );

    renderWithQuery(<ToolsGrid />);
    expect(screen.getByLabelText('Loading tools')).toBeInTheDocument();
  });

  it('shows inline error alert with Retry when /formats fails', async () => {
    server.use(
      http.get(`${API_URL}/formats`, () =>
        HttpResponse.json({ code: 'DOWN', message: 'Unavailable' }, { status: 503 }),
      ),
    );

    renderWithQuery(<ToolsGrid />);

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent(/could not refresh live format limits/i);
    });
    expect(screen.getByRole('button', { name: 'Retry' })).toBeInTheDocument();
  });

  it('has zero axe accessibility violations', async () => {
    const { container } = renderWithQuery(<ToolsGrid />);

    await waitFor(() => {
      expect(screen.getByText('PPT to PDF')).toBeInTheDocument();
    });

    const results = await axe.run(container);
    expect(results.violations).toEqual([]);
  });
});
