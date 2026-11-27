import Link from 'next/link';
import { ArrowLeftRight } from 'lucide-react';
import { ThemeToggle } from '@/components/theme-toggle';

export function SiteHeader() {
  return (
    <header className="border-b border-border bg-bg">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-4 px-4 sm:px-6">
        <Link
          href="/"
          className="inline-flex min-h-[44px] items-center gap-2.5 rounded-control px-1 font-heading text-lg font-bold tracking-tight text-text"
        >
          <span className="flex h-8 w-8 items-center justify-center rounded-control bg-primary text-primary-foreground">
            <ArrowLeftRight className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
          </span>
          <span>Convertly</span>
        </Link>

        <nav aria-label="Main navigation" className="flex items-center gap-2 sm:gap-4">
          <Link
            href="/#tools"
            className="inline-flex min-h-[44px] items-center rounded-control px-3 text-sm font-medium text-text-muted transition-colors hover:bg-surface hover:text-text"
          >
            All tools
          </Link>
          <Link
            href="/how-it-works"
            className="hidden min-h-[44px] items-center rounded-control px-3 text-sm font-medium text-text-muted transition-colors hover:bg-surface hover:text-text sm:inline-flex"
          >
            How it works
          </Link>
          <ThemeToggle />
        </nav>
      </div>
    </header>
  );
}
