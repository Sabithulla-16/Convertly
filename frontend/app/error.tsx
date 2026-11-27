'use client';

import { useEffect } from 'react';
import { AlertTriangle } from 'lucide-react';
import { Button } from '@/components/ui/button';

interface ErrorPageProps {
  error: Error & { digest?: string };
  reset: () => void;
}

export default function ErrorPage({ error, reset }: ErrorPageProps) {
  useEffect(() => {
    console.error(error);
  }, [error]);

  return (
    <div className="mx-auto flex max-w-xl flex-col items-start gap-4 px-4 py-16 sm:px-6">
      <div className="flex h-12 w-12 items-center justify-center rounded-card bg-status-error-tint text-status-error">
        <AlertTriangle className="h-6 w-6" strokeWidth={1.75} aria-hidden="true" />
      </div>
      <h1 className="font-heading text-2xl font-bold text-text">Something went wrong</h1>
      <p className="text-base text-text-muted">
        An unexpected error interrupted this page. Try reloading the view, or return to the home
        page to start a new conversion.
      </p>
      {error.digest && (
        <p className="font-mono text-xs text-text-muted">Reference: {error.digest}</p>
      )}
      <div className="flex flex-wrap gap-3 pt-2">
        <Button onClick={reset}>Try again</Button>
        <Button variant="outline" asChild>
          <a href="/">Back to Convertly</a>
        </Button>
      </div>
    </div>
  );
}
