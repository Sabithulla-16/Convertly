import Link from 'next/link';
import { ToolIconTile } from '@/features/tools/components/tool-icon';
import type { ToolMetadata } from '@/lib/tools';

export function RelatedTools({ tools }: { tools: ToolMetadata[] }) {
  if (tools.length === 0) return null;

  return (
    <section aria-labelledby="related-tools-heading" className="space-y-4 border-t border-border pt-8">
      <h2 id="related-tools-heading" className="font-heading text-xl font-bold text-text">
        Related tools
      </h2>
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
        {tools.map((tool) => (
          <Link
            key={tool.id}
            href={tool.href}
            className="flex min-h-[44px] flex-col gap-3 rounded-card border border-border bg-bg p-4 transition-colors duration-150 hover:border-primary hover:bg-surface"
          >
            <ToolIconTile icon={tool.icon} category={tool.category} />
            <div className="space-y-1">
              <h3 className="font-heading text-sm font-semibold text-text">{tool.name}</h3>
              <p className="text-xs leading-snug text-text-muted">{tool.description}</p>
            </div>
          </Link>
        ))}
      </div>
    </section>
  );
}
