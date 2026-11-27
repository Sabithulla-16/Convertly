import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { env } from '@/lib/env';

export const metadata: Metadata = {
  title: 'Terms of Service',
  description: 'Terms and acceptable use guidelines for Convertly.',
  alternates: { canonical: `${env.siteUrl}/terms` },
};

export default function TermsPage() {
  return (
    <div className="mx-auto max-w-3xl space-y-8 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs items={[{ label: 'Home', href: '/' }, { label: 'Terms' }]} />
        <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
          Terms of service
        </h1>
      </div>

      <div className="space-y-6 text-base leading-relaxed text-text-muted">
        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">Service scope</h2>
          <p>
            Convertly is provided as-is for converting and merging supported document, spreadsheet,
            presentation, image, and PDF files within published file size limits.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">Best-effort conversions</h2>
          <p>
            Some format pairs—such as PDF to DOCX or PPTX to DOCX—are marked as best-effort.
            Complex layouts, embedded fonts, or vector diagrams may not transfer identically.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">Acceptable use</h2>
          <p>
            Do not upload unlawful content or attempt to bypass rate limits or file size limits.
            Files are automatically deleted after 24 hours; always keep a local copy of your
            original files.
          </p>
        </section>
      </div>
    </div>
  );
}
