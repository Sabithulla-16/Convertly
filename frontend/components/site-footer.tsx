import Link from 'next/link';

export function SiteFooter() {
  return (
    <footer className="border-t border-border bg-surface">
      <div className="mx-auto flex max-w-6xl flex-col gap-4 px-4 py-8 sm:flex-row sm:items-center sm:justify-between sm:px-6">
        <div className="space-y-1">
          <p className="font-heading text-sm font-semibold text-text">Convertly</p>
          <p className="text-sm text-text-muted">
            Uploaded and converted files are automatically deleted after 24 hours.
          </p>
        </div>

        <nav aria-label="Footer navigation" className="flex flex-wrap items-center gap-4 text-sm">
          <Link
            href="/how-it-works"
            className="inline-flex min-h-[44px] items-center text-text-muted hover:text-text"
          >
            How it works
          </Link>
          <Link
            href="/privacy"
            className="inline-flex min-h-[44px] items-center text-text-muted hover:text-text"
          >
            Privacy
          </Link>
          <Link
            href="/terms"
            className="inline-flex min-h-[44px] items-center text-text-muted hover:text-text"
          >
            Terms
          </Link>
        </nav>
      </div>
    </footer>
  );
}
