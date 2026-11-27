import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getRelatedTools } from '@/lib/tools';

export const metadata: Metadata = {
  title: 'Merge PDF',
  description: 'Join multiple PDF files into one document in the exact order you choose.',
  alternates: { canonical: `${env.siteUrl}/merge-pdf` },
};

export default function MergePdfPage() {
  const related = getRelatedTools('merge-pdf', 'pdf');

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: 'Merge PDF' },
          ]}
        />
        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Merge PDF files
          </h1>
          <p className="text-base text-text-muted">
            Select two or more PDFs, drag or use the arrow buttons to set their order, and combine
            them into one file. Files up to 50 MB each are deleted automatically after 24 hours.
          </p>
        </div>
      </div>

      <ConverterWorkspace
        defaultSource="pdf"
        defaultTarget="pdf"
        allowMultiFile
        hideFormatSelectors
        toolMode="merge-pdf"
      />

      <RelatedTools tools={related} />
    </div>
  );
}
