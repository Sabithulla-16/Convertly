import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getRelatedTools } from '@/lib/tools';

export const metadata: Metadata = {
  title: 'Images to PDF',
  description: 'Combine JPG, PNG, or WEBP photos into one PDF in the order you choose.',
  alternates: { canonical: `${env.siteUrl}/images-to-pdf` },
};

export default function ImagesToPdfPage() {
  const related = getRelatedTools('images-to-pdf', 'images');

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: 'Images to PDF' },
          ]}
        />
        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Images to PDF
          </h1>
          <p className="text-base text-text-muted">
            Drop multiple photos, arrange their sequence, and combine them into one PDF document.
            Files up to 50 MB are deleted automatically after 24 hours.
          </p>
        </div>
      </div>

      <ConverterWorkspace
        defaultTarget="pdf"
        allowMultiFile
        hideFormatSelectors
        toolMode="images-to-pdf"
      />

      <RelatedTools tools={related} />
    </div>
  );
}
