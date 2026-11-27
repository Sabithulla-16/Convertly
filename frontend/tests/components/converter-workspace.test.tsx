import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import { http, HttpResponse } from 'msw';
import type { ReactNode } from 'react';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import * as uploadModule from '@/lib/api/upload';
import { server } from '@/tests/mocks/server';

const API_URL = 'http://localhost:8000';

function renderWithQuery(ui: ReactNode) {
  const client = new QueryClient({
    defaultOptions: {
      queries: { retry: false },
    },
  });
  return render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>);
}

describe('ConverterWorkspace', () => {
  beforeEach(() => {
    window.localStorage.clear();
    window.history.replaceState({}, '', '/');
    vi.restoreAllMocks();
  });

  it('completes the happy path from file selection to download card', async () => {
    vi.spyOn(uploadModule, 'uploadFileToSignedUrl').mockImplementation(
      async ({ onProgress }) => {
        onProgress?.({ loaded: 100, total: 100, percent: 100 });
      },
    );

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    const file = new File(['hello'], 'notes.docx', {
      type: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    });

    fireEvent.change(input, { target: { files: [file] } });

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /convert file/i })).toBeEnabled();
    });

    fireEvent.click(screen.getByRole('button', { name: /convert file/i }));

    await waitFor(() => {
      expect(screen.getByText('Conversion complete')).toBeInTheDocument();
    });

    expect(screen.getByRole('link', { name: /download file/i })).toHaveAttribute(
      'href',
      'https://storage.example.com/download/output.pdf',
    );
    expect(screen.getByText(/deleted in/i)).toBeInTheDocument();
  });

  it('shows inline validation error for oversized PPTX without uploading', async () => {
    const uploadSpy = vi.spyOn(uploadModule, 'uploadFileToSignedUrl');

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    const bigPptx = new File(['x'], 'deck.pptx');
    Object.defineProperty(bigPptx, 'size', { value: 20 * 1024 * 1024 });

    fireEvent.change(input, { target: { files: [bigPptx] } });

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent(
        'PPTX files must be under 15 MB. Yours is 20.0 MB.',
      );
    });
    expect(uploadSpy).not.toHaveBeenCalled();
  });

  it('shows Retry-After countdown on 503 and allows cancelling', async () => {
    vi.spyOn(uploadModule, 'uploadFileToSignedUrl').mockResolvedValue(undefined);
    server.use(
      http.post(`${API_URL}/jobs`, () =>
        HttpResponse.json(
          { code: 'SERVER_BUSY', message: 'Busy' },
          { status: 503, headers: { 'Retry-After': '9' } },
        ),
      ),
    );

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    const file = new File(['hello'], 'notes.docx');
    fireEvent.change(input, { target: { files: [file] } });

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /convert file/i })).toBeEnabled();
    });

    fireEvent.click(screen.getByRole('button', { name: /convert file/i }));

    await waitFor(() => {
      expect(screen.getByText(/server is busy, retrying in/i)).toBeInTheDocument();
    });
    expect(screen.getByText('9s')).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /cancel/i }));
    expect(screen.getByText('Conversion cancelled')).toBeInTheDocument();
  });

  it('renders job failed reason and Try again action', async () => {
    vi.spyOn(uploadModule, 'uploadFileToSignedUrl').mockResolvedValue(undefined);
    server.use(
      http.get(`${API_URL}/jobs/:id`, () =>
        HttpResponse.json({
          id: 'job_123',
          status: 'failed',
          error_message: 'Corrupted DOCX archive.',
          warnings: [],
        }),
      ),
    );

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    fireEvent.change(input, { target: { files: [new File(['hello'], 'notes.docx')] } });

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /convert file/i })).toBeEnabled();
    });
    fireEvent.click(screen.getByRole('button', { name: /convert file/i }));

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent('Corrupted DOCX archive.');
    });
    expect(screen.getByRole('button', { name: /try again/i })).toBeInTheDocument();
  });

  it('renders expired explanation for 24h auto-deleted jobs', async () => {
    vi.spyOn(uploadModule, 'uploadFileToSignedUrl').mockResolvedValue(undefined);
    server.use(
      http.get(`${API_URL}/jobs/:id`, () =>
        HttpResponse.json({
          id: 'job_123',
          status: 'expired',
          warnings: [],
        }),
      ),
    );

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    fireEvent.change(input, { target: { files: [new File(['hello'], 'notes.docx')] } });

    await waitFor(() => {
      expect(screen.getByRole('button', { name: /convert file/i })).toBeEnabled();
    });
    fireEvent.click(screen.getByRole('button', { name: /convert file/i }));

    await waitFor(() => {
      expect(screen.getByRole('alert')).toHaveTextContent(/deleted after 24 hours/i);
    });
  });

  it('shows format skeleton while /formats is loading', async () => {
    server.use(
      http.get(`${API_URL}/formats`, async () => {
        await new Promise((resolve) => setTimeout(resolve, 250));
        return HttpResponse.json([{ source: 'docx', target: 'pdf', best_effort: false }]);
      }),
    );

    renderWithQuery(<ConverterWorkspace />);

    const input = screen.getByLabelText('Choose file to convert') as HTMLInputElement;
    fireEvent.change(input, { target: { files: [new File(['hello'], 'notes.docx')] } });

    expect(await screen.findByLabelText('Loading supported formats')).toBeInTheDocument();

    await waitFor(() => {
      expect(screen.getByLabelText('Convert to')).toBeInTheDocument();
    });
  });
});
