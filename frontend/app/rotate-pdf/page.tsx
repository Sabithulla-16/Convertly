import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getRelatedTools } from '@/lib/tools';

export const metadata: Metadata = {
  title: 'Rotate PDF',
  description: 'Rotate PDF pages by 90°, 180°, or 270° to fix sideways or upside-down scans.',
  alternates: { canonical: `${env.siteUrl}/rotate-pdf` },
};

export default function RotatePdfPage() {
  const related = getRelatedTools('rotate-pdf', 'pdf');

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: 'Rotate PDF' },
          ]}
        />
        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Rotate PDF pages
          </h1>
          <p className="text-base text-text-muted">
            Upload a PDF (max 50 MB), choose the rotation angle in degrees, and optionally specify
            which pages to rotate. Files are deleted automatically after 24 hours.
          </p>
        </div>
      </div>

      <ConverterWorkspace
        defaultSource="pdf"
        defaultTarget="pdf"
        hideFormatSelectors
        toolMode="rotate-pdf"
      />

      <RelatedTools tools={related} />
    </div>
  );
}
