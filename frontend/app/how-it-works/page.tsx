import type { Metadata } from 'next';
import { Breadcrumbs } from '@/components/breadcrumbs';
import { env } from '@/lib/env';

export const metadata: Metadata = {
  title: 'How It Works',
  description: 'How Convertly uploads, converts, and automatically deletes files after 24 hours.',
  alternates: { canonical: `${env.siteUrl}/how-it-works` },
};

export default function HowItWorksPage() {
  return (
    <div className="mx-auto max-w-3xl space-y-8 px-4 py-10 sm:px-6 sm:py-12">
      <div>
        <Breadcrumbs items={[{ label: 'Home', href: '/' }, { label: 'How it works' }]} />
        <h1 className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl">
          How Convertly works
        </h1>
      </div>

      <div className="space-y-6 text-base leading-relaxed text-text-muted">
        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">
            1. Direct upload to object storage
          </h2>
          <p>
            When you select a file, Convertly checks its extension and size in your browser first
            (up to 15 MB for Office files, 50 MB for PDFs, images, and data files). Your browser
            then uploads the file directly to encrypted object storage using a short-lived signed
            URL.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">
            2. Background conversion job
          </h2>
          <p>
            Once uploaded, a conversion job is queued on the worker. If the free-tier API server was
            asleep, Convertly wakes it automatically and shows elapsed time while it starts.
          </p>
        </section>

        <section className="space-y-2">
          <h2 className="font-heading text-xl font-bold text-text">
            3. Signed download and 24-hour deletion
          </h2>
          <p>
            When your job finishes, you receive a signed download link. Both your original upload
            and converted output are deleted automatically after 24 hours.
          </p>
        </section>
      </div>
    </div>
  );
}
