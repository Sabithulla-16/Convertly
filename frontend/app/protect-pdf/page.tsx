import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { RelatedTools } from '@/features/tools/components/related-tools';
import { env } from '@/lib/env';
import { getRelatedTools } from '@/lib/tools';

export const metadata: Metadata = {
  title: 'Protect or Unlock PDF',
  description: 'Add password protection to a PDF or unlock a password-protected PDF.',
  alternates: { canonical: `${env.siteUrl}/protect-pdf` },
};

export default function ProtectPdfPage() {
  const related = getRelatedTools('protect-pdf', 'pdf');

  return (
    <div className="mx-auto max-w-6xl space-y-10 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs
          items={[
            { label: 'Home', href: '/' },
            { label: 'Tools', href: '/#tools' },
            { label: 'Protect / Unlock PDF' },
          ]}
        />
        <div className="max-w-2xl space-y-3">
          <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
            Protect or unlock PDF
          </h1>
          <p className="text-base text-text-muted">
            Upload a PDF (max 50 MB) to encrypt it with a password or remove an existing password.
            Files are deleted automatically after 24 hours.
          </p>
        </div>
      </div>

      <ConverterWorkspace
        defaultSource="pdf"
        defaultTarget="pdf"
        hideFormatSelectors
        toolMode="protect-pdf"
      />

      <RelatedTools tools={related} />
    </div>
  );
}
