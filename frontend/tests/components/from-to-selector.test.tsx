import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { http, HttpResponse } from 'msw';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it } from 'vitest';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { server } from '@/tests/mocks/server';

const API_URL = 'http://localhost:8000';

function renderWithQuery(ui: ReactNode) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false } },
  });
  return render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>);
}

describe('From/To selector (Step 2 & 3)', () => {
  beforeEach(() => {
    window.localStorage.clear();
    window.history.replaceState({}, '', '/');
    server.use(
      http.get(`${API_URL}/formats`, () =>
        HttpResponse.json([
          { source: 'pptx', target: 'pdf', best_effort: false, max_size_mb: 15 },
          { source: 'docx', target: 'pdf', best_effort: false, max_size_mb: 15 },
          { source: 'png', target: 'jpg', best_effort: false, max_size_mb: 50 },
          { source: 'jpg', target: 'png', best_effort: false, max_size_mb: 50 },
        ]),
      ),
    );
  });

  it('supports format-first entry via FormatSelect and rejects mismatched dropped file', async () => {
    renderWithQuery(<ConverterWorkspace />);

    const fromTrigger = await screen.findByRole('combobox', { name: 'From' });
    fireEvent.click(fromTrigger);

    const pptxOption = await screen.findByRole('option', { name: /PPTX/i });
    fireEvent.click(pptxOption);

    expect(screen.getByText('Drop a PPTX file here')).toBeInTheDocument();
    expect(window.location.search).toContain('from=pptx');

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    fireEvent.change(input, { target: { files: [new File(['hello'], 'photo.png')] } });

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent(
        'Expected a PPTX file. You dropped a PNG file.',
      );
    });
  });

  it('locks From in file-first mode and unlocks on Edit click', async () => {
    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    fireEvent.change(input, { target: { files: [new File(['hello'], 'notes.docx')] } });

    const fromTrigger = await screen.findByRole('combobox', { name: 'From' });
    await waitFor(() => {
      expect(fromTrigger).toBeDisabled();
    });

    fireEvent.click(screen.getByRole('button', { name: /edit/i }));
    expect(fromTrigger).toBeEnabled();
  });

  it('enables Swap only when reverse pair is supported', async () => {
    renderWithQuery(<ConverterWorkspace defaultSource="pptx" defaultTarget="pdf" />);

    await waitFor(() => {
      expect(screen.getByRole('combobox', { name: 'From' })).toHaveTextContent(/PPTX/i);
    });

    const swapBtnDisabled = screen.getByRole('button', { name: /not supported/i });
    expect(swapBtnDisabled).toBeDisabled();

    fireEvent.click(screen.getByRole('combobox', { name: 'From' }));
    fireEvent.click(await screen.findByRole('option', { name: /PNG/i }));

    await waitFor(() => {
      expect(screen.getByRole('combobox', { name: 'Convert to' })).toHaveTextContent(/JPG/i);
    });

    const swapBtn = screen.getByRole('button', { name: 'Swap source and target formats' });
    expect(swapBtn).toBeEnabled();

    fireEvent.click(swapBtn);
    expect(screen.getByRole('combobox', { name: 'From' })).toHaveTextContent(/JPG/i);
    expect(screen.getByRole('combobox', { name: 'Convert to' })).toHaveTextContent(/PNG/i);
  });
});
