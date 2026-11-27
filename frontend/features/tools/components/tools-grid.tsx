'use client';

import { useMemo, useRef, useState, type KeyboardEvent } from 'react';
import Link from 'next/link';
import { AlertCircle, Search } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
import type { ConverterCategory } from '@/features/converter/types';
import { ToolIconTile } from '@/features/tools/components/tool-icon';
import { useFormats } from '@/hooks/use-formats';
import {
  CATEGORY_LABELS,
  CATEGORY_ORDER,
  TOOLS_CATALOG,
  type ToolMetadata,
} from '@/lib/tools';
import { cn } from '@/lib/utils';

export interface ToolsGridProps {
  /** Optional override for testing or pre-loaded server data. */
  tools?: ToolMetadata[];
}

export function ToolsGrid({ tools = TOOLS_CATALOG }: ToolsGridProps) {
  const [selectedCategory, setSelectedCategory] = useState<ConverterCategory | 'all'>('all');
  const [searchQuery, setSearchQuery] = useState('');
  const tabRefs = useRef<Array<HTMLButtonElement | null>>([]);

  const formatsQuery = useFormats();
  const formatFlagsMap = useMemo(() => {
    const map = new Map<string, { bestEffort: boolean; maxSizeMb?: number }>();
    for (const pair of formatsQuery.data ?? []) {
      map.set(`${pair.source.toLowerCase()}-${pair.target.toLowerCase()}`, {
        bestEffort: Boolean(pair.best_effort),
        maxSizeMb: pair.max_size_mb,
      });
    }
    return map;
  }, [formatsQuery.data]);

  const enrichedTools = useMemo(() => {
    return tools.map((tool) => {
      if (!tool.source || !tool.target) return tool;
      const flags = formatFlagsMap.get(
        `${tool.source.toLowerCase()}-${tool.target.toLowerCase()}`,
      );
      if (!flags) return tool;
      return {
        ...tool,
        bestEffort: flags.bestEffort,
        maxSizeMb: flags.maxSizeMb ?? tool.maxSizeMb,
      };
    });
  }, [tools, formatFlagsMap]);

  const filteredTools = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return enrichedTools.filter((tool) => {
      const matchesCategory = selectedCategory === 'all' || tool.category === selectedCategory;
      if (!matchesCategory) return false;
      if (!q) return true;
      return (
        tool.name.toLowerCase().includes(q) ||
        tool.description.toLowerCase().includes(q) ||
        CATEGORY_LABELS[tool.category].toLowerCase().includes(q) ||
        (tool.source && tool.source.toLowerCase().includes(q)) ||
        (tool.target && tool.target.toLowerCase().includes(q))
      );
    });
  }, [enrichedTools, selectedCategory, searchQuery]);

  const handleTabKeyDown = (event: KeyboardEvent<HTMLButtonElement>, index: number) => {
    if (event.key !== 'ArrowRight' && event.key !== 'ArrowLeft') return;
    event.preventDefault();
    const nextIndex =
      event.key === 'ArrowRight'
        ? (index + 1) % CATEGORY_ORDER.length
        : (index - 1 + CATEGORY_ORDER.length) % CATEGORY_ORDER.length;
    const nextCategory = CATEGORY_ORDER[nextIndex];
    if (nextCategory) {
      setSelectedCategory(nextCategory);
      tabRefs.current[nextIndex]?.focus();
    }
  };

  return (
    <section id="tools" aria-labelledby="tools-heading" className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between">
        <div className="space-y-1">
          <h2 id="tools-heading" className="font-heading text-2xl font-bold text-text">
            Conversion and PDF tools
          </h2>
          <p className="text-sm text-text-muted">
            Pick a format pair or PDF utility to open it directly.
          </p>
        </div>

        <div className="relative w-full sm:max-w-xs">
          <Search
            className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-text-muted"
            strokeWidth={1.75}
            aria-hidden="true"
          />
          <input
            type="search"
            aria-label="Search tools"
            placeholder="Search tools, e.g. PPT to PDF"
            value={searchQuery}
            onChange={(e) => setSearchQuery(e.target.value)}
            className="min-h-[44px] w-full rounded-control border border-border bg-surface py-2 pl-9 pr-3 text-sm text-text placeholder:text-text-muted focus:border-primary"
          />
        </div>
      </div>

      <div
        role="tablist"
        aria-label="Tool categories"
        className="flex flex-wrap gap-2"
      >
        {CATEGORY_ORDER.map((category, index) => {
          const isSelected = selectedCategory === category;
          return (
            <button
              key={category}
              ref={(el) => {
                tabRefs.current[index] = el;
              }}
              type="button"
              role="tab"
              aria-selected={isSelected}
              tabIndex={isSelected ? 0 : -1}
              onClick={() => setSelectedCategory(category)}
              onKeyDown={(e) => handleTabKeyDown(e, index)}
              className={cn(
                'inline-flex min-h-[44px] items-center rounded-pill border px-4 py-1.5 text-sm font-medium transition-colors duration-150',
                isSelected
                  ? 'border-primary bg-primary text-primary-foreground'
                  : 'border-border bg-surface text-text-muted hover:bg-bg hover:text-text',
              )}
            >
              {CATEGORY_LABELS[category]}
            </button>
          );
        })}
      </div>

      {formatsQuery.isError && (
        <div
          role="alert"
          className="flex flex-wrap items-center justify-between gap-3 rounded-card border border-border bg-status-error-tint px-4 py-3 text-sm text-text"
        >
          <div className="flex items-center gap-2.5">
            <AlertCircle
              className="h-4 w-4 shrink-0 text-status-error"
              strokeWidth={1.75}
              aria-hidden="true"
            />
            <span>Could not refresh live format limits. Showing standard tool list.</span>
          </div>
          <Button
            type="button"
            variant="outline"
            size="sm"
            onClick={() => void formatsQuery.refetch()}
          >
            Retry
          </Button>
        </div>
      )}

      {formatsQuery.isLoading ? (
        <div
          aria-label="Loading tools"
          className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4"
        >
          {Array.from({ length: 8 }).map((_, i) => (
            <div
              key={i}
              className="space-y-3 rounded-card border border-border bg-surface p-4"
            >
              <Skeleton className="h-10 w-10" />
              <Skeleton className="h-5 w-2/3" />
              <Skeleton className="h-4 w-full" />
            </div>
          ))}
        </div>
      ) : filteredTools.length === 0 ? (
        <div className="flex flex-col items-start gap-3 rounded-card border border-border bg-surface p-6">
          <p className="font-heading text-base font-semibold text-text">
            No tools match &ldquo;{searchQuery}&rdquo;
          </p>
          <p className="text-sm text-text-muted">
            Try a different file extension or clear your search to see all available tools.
          </p>
          <Button
            type="button"
            variant="secondary"
            onClick={() => {
              setSearchQuery('');
              setSelectedCategory('all');
            }}
          >
            Browse all tools
          </Button>
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-4">
          {filteredTools.map((tool) => (
            <Link
              key={tool.id}
              href={tool.href}
              className="group flex min-h-[44px] flex-col justify-between gap-4 rounded-card border border-border bg-bg p-4 transition-colors duration-150 hover:border-primary hover:bg-surface"
            >
              <div className="space-y-3">
                <div className="flex items-start justify-between gap-2">
                  <ToolIconTile icon={tool.icon} category={tool.category} />
                  <div className="flex flex-wrap justify-end gap-1.5">
                    {tool.maxSizeMb && (
                      <span className="rounded-pill border border-border bg-surface px-2.5 py-0.5 font-mono text-[11px] text-text-muted">
                        Max {tool.maxSizeMb} MB
                      </span>
                    )}
                    {tool.bestEffort && (
                      <span className="rounded-pill bg-status-warning-tint px-2.5 py-0.5 text-[11px] font-medium text-status-warning">
                        Best-effort
                      </span>
                    )}
                  </div>
                </div>

                <div className="space-y-1">
                  <h3 className="font-heading text-base font-semibold text-text group-hover:text-primary-text">
                    {tool.name}
                  </h3>
                  <p className="text-sm leading-snug text-text-muted">{tool.description}</p>
                </div>
              </div>
            </Link>
          ))}
        </div>
      )}
    </section>
  );
}
