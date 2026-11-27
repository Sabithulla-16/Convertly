import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getRelatedTools } from '@/lib/tools';

export const metadata: Metadata = {
  title: 'Compress PDF',
  description: 'Reduce PDF file size for email attachments and web uploads.',
  alternates: { canonical: `${env.siteUrl}/compress-pdf` },
};

export default function CompressPdfPage() {
  const related = getRelatedTools('compress-pdf', 'pdf');

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: 'Compress PDF' },
          ]}
        />
        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Compress PDF
          </h1>
          <p className="text-base text-text-muted">
            Shrink oversized PDFs up to 50 MB while keeping text readable. Uploaded and output files
            are deleted automatically after 24 hours.
          </p>
        </div>
      </div>

      <ConverterWorkspace
        defaultSource="pdf"
        defaultTarget="pdf"
        hideFormatSelectors
        toolMode="compress-pdf"
      />

      <RelatedTools tools={related} />
    </div>
  );
}
