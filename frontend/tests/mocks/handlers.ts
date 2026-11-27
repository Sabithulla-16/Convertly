import { http, HttpResponse } from 'msw';

const API_URL = 'http://localhost:8000';

export const handlers = [
  http.get(`${API_URL}/health`, () => {
    return HttpResponse.json({ status: 'ok' });
  }),

  http.get(`${API_URL}/formats`, () => {
    return HttpResponse.json({
      total_pairs: 3,
      pairs: [
        { source: 'docx', target: 'pdf', converter: 'libreoffice' },
        { source: 'pptx', target: 'docx', converter: 'libreoffice', best_effort: true },
        { source: 'png', target: 'jpg', converter: 'pillow' },
      ],
      by_source: {
        docx: ['pdf'],
        pptx: ['docx'],
        png: ['jpg'],
      },
    });
  }),

  http.post(`${API_URL}/uploads/sign`, async ({ request }) => {
    const body = (await request.json()) as { filename: string; size_bytes: number };
    return HttpResponse.json({
      upload_url: `https://storage.example.com/upload/${encodeURIComponent(body.filename)}`,
      object_path: `uploads/mock-${body.filename}`,
    });
  }),

  http.post(`${API_URL}/jobs`, () => {
    return HttpResponse.json({
      id: 'job_123',
      status: 'queued',
    });
  }),

  http.get(`${API_URL}/jobs/:id`, ({ params }) => {
    return HttpResponse.json({
      id: String(params.id),
      status: 'done',
      warnings: [],
      download_url: 'https://storage.example.com/download/output.pdf',
      expires_at: new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString(),
    });
  }),
];
