import { Clock, Lock, Server } from 'lucide-react';
import { ConverterWorkspace } from '@/features/converter/components/converter-workspace';
import { ToolsGrid } from '@/features/tools/components/tools-grid';

const TRUST_POINTS = [
  {
    icon: Clock,
    title: 'Deleted after 24 hours',
    description:
      'Uploaded and converted files expire automatically after 24 hours with no manual cleanup needed.',
  },
  {
    icon: Server,
    title: 'Direct storage upload',
    description:
      'Files upload directly to encrypted object storage via signed URLs instead of sitting in memory.',
  },
  {
    icon: Lock,
    title: 'No account required',
    description:
      'Convert documents, spreadsheets, images, and PDFs right away without creating an account.',
  },
] as const;

export default function HomePage() {
  return (
    <div className="mx-auto max-w-6xl space-y-12 px-4 py-12 sm:px-6 sm:py-16">
      <div className="space-y-8">
        <section aria-labelledby="hero-heading" className="max-w-2xl space-y-4">
          <h1
            id="hero-heading"
            className="font-heading text-3xl font-bold tracking-tight text-text sm:text-4xl"
          >
            Convert and merge files without friction
          </h1>
          <p className="text-base leading-relaxed text-text-muted">
            Upload documents, spreadsheets, presentations, images, or PDFs. Files up to 50 MB
            (15 MB for Office files) are processed directly and deleted automatically after 24
            hours.
          </p>
        </section>

        <ConverterWorkspace allowMultiFile />
      </div>

      <ToolsGrid />

      <section
        aria-labelledby="trust-heading"
        className="space-y-6 border-t border-border pt-10"
      >
        <h2 id="trust-heading" className="font-heading text-xl font-bold text-text">
          Built for straightforward, private file handling
        </h2>
        <div className="grid grid-cols-1 gap-6 md:grid-cols-3">
          {TRUST_POINTS.map(({ icon: Icon, title, description }) => (
            <div key={title} className="space-y-2">
              <div className="flex h-9 w-9 items-center justify-center rounded-control bg-primary-tint text-primary-text">
                <Icon className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
              </div>
              <h3 className="font-heading text-base font-semibold text-text">{title}</h3>
              <p className="text-sm leading-relaxed text-text-muted">{description}</p>
            </div>
          ))}
        </div>
      </section>
    </div>
  );
}
