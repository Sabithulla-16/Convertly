import Link from 'next/link';
import { FileQuestion } from 'lucide-react';
import { Button } from '@/components/ui/button';

export default function NotFoundPage() {
  return (
    <div className="mx-auto flex max-w-xl flex-col items-start gap-4 px-4 py-16 sm:px-6">
      <div className="flex h-12 w-12 items-center justify-center rounded-card bg-primary-tint text-primary-text">
        <FileQuestion className="h-6 w-6" strokeWidth={1.75} aria-hidden="true" />
      </div>
      <h1 className="font-heading text-2xl font-bold text-text">Page not found</h1>
      <p className="text-base text-text-muted">
        The conversion tool or page you requested does not exist or may have moved.
      </p>
      <div className="pt-2">
        <Button asChild>
          <Link href="/">Go to converter</Link>
        </Button>
      </div>
    </div>
  );
}
