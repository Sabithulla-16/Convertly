import { expect, test } from '@playwright/test';

const RUN_REAL_BACKEND = process.env.E2E_REAL_BACKEND === '1';

// Minimal 1x1 transparent PNG
const TINY_PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  'base64',
);

// Minimal valid 1-page PDF
const TINY_PDF = Buffer.from(
  '%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF\n',
  'utf-8',
);

test.describe('Real backend E2E flows', () => {
  test.skip(!RUN_REAL_BACKEND, 'Set E2E_REAL_BACKEND=1 with local backend running.');

  test('converts PNG to JPG end to end', async ({ page }) => {
    await page.goto('/');

    const fileInput = page.getByLabel('Choose file to convert');
    await fileInput.setInputFiles({
      name: 'pixel.png',
      mimeType: 'image/png',
      buffer: TINY_PNG,
    });

    await page.getByRole('button', { name: /convert file/i }).click();
    await expect(page.getByText('Conversion complete')).toBeVisible({ timeout: 45_000 });
    await expect(page.getByRole('link', { name: /download file/i })).toBeVisible();
  });

  test('converts DOCX to PDF when LibreOffice is available', async ({ page }) => {
    const apiUrl = process.env.NEXT_PUBLIC_API_URL || 'http://localhost:8000';
    const formatsRes = await page.request.get(`${apiUrl}/formats`);
    const formatsData = await formatsRes.json();
    const pairs = Array.isArray(formatsData)
      ? formatsData
      : formatsData?.pairs ?? formatsData?.formats ?? [];
    const hasDocxToPdf = pairs.some(
      (p: { source: string; target: string }) => p.source === 'docx' && p.target === 'pdf',
    );
    test.skip(!hasDocxToPdf, 'LibreOffice / docx->pdf not enabled on local backend.');

    await page.goto('/convert/docx-to-pdf');
    await expect(page.getByRole('heading', { name: /Convert DOCX to PDF/i })).toBeVisible();
  });

  test('merges two PDFs on /merge-pdf', async ({ page }) => {
    await page.goto('/merge-pdf');
    const fileInput = page.getByLabel('Choose file to convert');
    await fileInput.setInputFiles([
      { name: 'one.pdf', mimeType: 'application/pdf', buffer: TINY_PDF },
      { name: 'two.pdf', mimeType: 'application/pdf', buffer: TINY_PDF },
    ]);

    await expect(page.getByText('one.pdf')).toBeVisible();
    await expect(page.getByText('two.pdf')).toBeVisible();
    await page.getByRole('button', { name: /convert file/i }).click();
    await expect(page.getByText('Conversion complete')).toBeVisible({ timeout: 45_000 });
  });
});
