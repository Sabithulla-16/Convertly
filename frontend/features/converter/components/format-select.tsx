'use client';

import { useId, useMemo, useRef, useState, type KeyboardEvent } from 'react';
import * as Dialog from '@radix-ui/react-dialog';
import * as Popover from '@radix-ui/react-popover';
import {
  Check,
  ChevronDown,
  FileCode,
  FileImage,
  FileSpreadsheet,
  FileText,
  Presentation,
  Search,
  X,
  type LucideIcon,
} from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Skeleton } from '@/components/ui/skeleton';
import type { ConverterCategory } from '@/features/converter/types';
import { useIsMobile } from '@/hooks/use-media-query';
import { getCategoryForFormat, getFormatDescriptor } from '@/lib/formats/targets';
import { CATEGORY_LABELS } from '@/lib/tools';
import { cn } from '@/lib/utils';

const CATEGORY_ICON: Record<ConverterCategory, LucideIcon> = {
  documents: FileText,
  spreadsheets: FileSpreadsheet,
  presentations: Presentation,
  pdf: FileText,
  images: FileImage,
  text: FileCode,
};

const CATEGORY_TILE_CLASSES: Record<ConverterCategory, string> = {
  documents: 'bg-category-documents-tint text-category-documents',
  spreadsheets: 'bg-category-spreadsheets-tint text-category-spreadsheets',
  presentations: 'bg-category-presentations-tint text-category-presentations',
  pdf: 'bg-category-pdf-tint text-category-pdf',
  images: 'bg-category-images-tint text-category-images',
  text: 'bg-category-text-tint text-category-text',
};

const GROUP_ORDER: ConverterCategory[] = [
  'documents',
  'spreadsheets',
  'presentations',
  'pdf',
  'images',
  'text',
];

export interface FormatOption {
  value: string;
  label?: string;
  descriptor?: string;
  disabled?: boolean;
  disabledReason?: string;
  bestEffort?: boolean;
  maxSizeMb?: number;
}

export interface FormatSelectProps {
  id?: string;
  label: string;
  placeholder?: string;
  value: string;
  options: FormatOption[];
  disabled?: boolean;
  loading?: boolean;
  error?: boolean;
  onRetry?: () => void;
  onChange: (value: string) => void;
}

export function FormatSelect({
  id,
  label,
  placeholder = 'Select format',
  value,
  options,
  disabled = false,
  loading = false,
  error = false,
  onRetry,
  onChange,
}: FormatSelectProps) {
  const generatedId = useId();
  const triggerId = id ?? generatedId;
  const listboxId = `${triggerId}-listbox`;
  const isMobile = useIsMobile();

  const [open, setOpen] = useState(false);
  const [search, setSearch] = useState('');
  const [activeIndex, setActiveIndex] = useState(0);
  const searchInputRef = useRef<HTMLInputElement>(null);

  const selectedOption = options.find(
    (opt) => opt.value.toLowerCase() === value.toLowerCase(),
  );

  const filteredOptions = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return options;
    return options.filter((opt) => {
      const desc = (opt.descriptor ?? getFormatDescriptor(opt.value)).toLowerCase();
      return opt.value.toLowerCase().includes(q) || desc.includes(q);
    });
  }, [options, search]);

  const groupedOptions = useMemo(() => {
    const groups = new Map<ConverterCategory, FormatOption[]>();
    for (const cat of GROUP_ORDER) groups.set(cat, []);
    for (const opt of filteredOptions) {
      const cat = getCategoryForFormat(opt.value);
      groups.get(cat)?.push(opt);
    }
    return GROUP_ORDER.map((cat) => ({
      category: cat,
      label: CATEGORY_LABELS[cat],
      items: groups.get(cat) ?? [],
    })).filter((g) => g.items.length > 0);
  }, [filteredOptions]);

  const flatEnabled = useMemo(
    () => groupedOptions.flatMap((g) => g.items).filter((opt) => !opt.disabled),
    [groupedOptions],
  );

  const handleOpenChange = (nextOpen: boolean) => {
    if (disabled) return;
    setOpen(nextOpen);
    if (nextOpen) {
      setSearch('');
      setActiveIndex(0);
    }
  };

  const selectValue = (val: string) => {
    onChange(val);
    setOpen(false);
  };

  const handleKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (flatEnabled.length === 0) return;

    if (event.key === 'ArrowDown') {
      event.preventDefault();
      setActiveIndex((prev) => (prev + 1) % flatEnabled.length);
    } else if (event.key === 'ArrowUp') {
      event.preventDefault();
      setActiveIndex((prev) => (prev - 1 + flatEnabled.length) % flatEnabled.length);
    } else if (event.key === 'Home') {
      event.preventDefault();
      setActiveIndex(0);
    } else if (event.key === 'End') {
      event.preventDefault();
      setActiveIndex(flatEnabled.length - 1);
    } else if (event.key === 'Enter') {
      const target = flatEnabled[activeIndex];
      if (target) {
        event.preventDefault();
        selectValue(target.value);
      }
    }
  };

  const SelectedCategory = selectedOption
    ? getCategoryForFormat(selectedOption.value)
    : 'documents';
  const SelectedIcon = CATEGORY_ICON[SelectedCategory];

  const listContent = (
    <div onKeyDown={handleKeyDown} className="flex flex-col">
      <div className="border-b border-border p-2">
        <div className="relative">
          <Search
            className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-text-muted"
            strokeWidth={1.75}
            aria-hidden="true"
          />
          <input
            ref={searchInputRef}
            type="text"
            autoFocus
            value={search}
            onChange={(e) => {
              setSearch(e.target.value);
              setActiveIndex(0);
            }}
            placeholder="Search format, e.g. PDF"
            aria-label={`Search ${label} format`}
            className="min-h-[44px] w-full rounded-control border border-border bg-surface py-2 pl-9 pr-3 text-sm text-text placeholder:text-text-muted focus:border-primary sm:min-h-[38px]"
          />
        </div>
      </div>

      {error ? (
        <div className="space-y-2 p-4 text-sm">
          <p className="text-status-error">Could not load format list.</p>
          {onRetry && (
            <Button type="button" variant="outline" size="sm" onClick={onRetry}>
              Retry
            </Button>
          )}
        </div>
      ) : loading ? (
        <div className="space-y-2 p-3" aria-label="Loading formats">
          {Array.from({ length: 4 }).map((_, i) => (
            <Skeleton key={i} className="h-11 w-full" />
          ))}
        </div>
      ) : groupedOptions.length === 0 ? (
        <div className="space-y-2 p-4 text-center">
          <p className="text-sm text-text-muted">No format matches &lsquo;{search}&rsquo;</p>
          <Button
            type="button"
            variant="secondary"
            size="sm"
            onClick={() => setSearch('')}
          >
            Clear search
          </Button>
        </div>
      ) : (
        <div
          id={listboxId}
          role="listbox"
          aria-label={label}
          className="max-h-72 overflow-y-auto p-1.5"
        >
          {groupedOptions.map((group) => (
            <div key={group.category} className="py-1">
              <div className="px-2.5 py-1 text-xs font-semibold text-text-muted">
                {group.label}
              </div>
              {group.items.map((opt) => {
                const isSelected = opt.value.toLowerCase() === value.toLowerCase();
                const enabledIdx = flatEnabled.findIndex((e) => e.value === opt.value);
                const isActive = !opt.disabled && enabledIdx === activeIndex;
                const Icon = CATEGORY_ICON[group.category];
                const descriptor = opt.descriptor ?? getFormatDescriptor(opt.value);

                return (
                  <button
                    key={opt.value}
                    type="button"
                    role="option"
                    aria-selected={isSelected}
                    aria-disabled={opt.disabled || undefined}
                    disabled={opt.disabled}
                    onClick={() => {
                      if (!opt.disabled) selectValue(opt.value);
                    }}
                    className={cn(
                      'flex min-h-[44px] w-full items-center justify-between gap-3 rounded-control px-2.5 py-2 text-left transition-colors duration-100',
                      opt.disabled
                        ? 'cursor-not-allowed opacity-50'
                        : isSelected
                          ? 'bg-primary-tint text-text'
                          : isActive
                            ? 'bg-surface text-text'
                            : 'text-text hover:bg-surface',
                    )}
                  >
                    <div className="flex min-w-0 items-center gap-3">
                      <span
                        className={cn(
                          'flex h-8 w-8 shrink-0 items-center justify-center rounded-control',
                          CATEGORY_TILE_CLASSES[group.category],
                        )}
                      >
                        <Icon className="h-5 w-5" strokeWidth={1.75} aria-hidden="true" />
                      </span>
                      <div className="min-w-0">
                        <p className="text-sm font-semibold text-text">
                          {opt.label ?? opt.value.toUpperCase()}
                        </p>
                        <p className="truncate text-xs text-text-muted">
                          {opt.disabled && opt.disabledReason ? opt.disabledReason : descriptor}
                        </p>
                      </div>
                    </div>

                    <div className="flex shrink-0 items-center gap-2">
                      {!opt.disabled && opt.bestEffort && (
                        <span className="rounded-pill bg-status-warning-tint px-2 py-0.5 text-[11px] font-medium text-status-warning">
                          Best-effort
                        </span>
                      )}
                      {!opt.disabled && opt.maxSizeMb && opt.maxSizeMb < 50 && (
                        <span className="rounded-pill border border-border bg-surface px-2 py-0.5 font-mono text-[11px] text-text-muted">
                          Max {opt.maxSizeMb} MB
                        </span>
                      )}
                      {isSelected && (
                        <Check
                          className="h-4 w-4 text-primary-text"
                          strokeWidth={1.75}
                          aria-hidden="true"
                        />
                      )}
                    </div>
                  </button>
                );
              })}
            </div>
          ))}
        </div>
      )}
    </div>
  );

  const triggerButton = (
    <button
      id={triggerId}
      type="button"
      role="combobox"
      aria-expanded={open}
      aria-controls={listboxId}
      aria-haspopup="listbox"
      disabled={disabled}
      onClick={() => handleOpenChange(!open)}
      className={cn(
        'flex min-h-[44px] w-full items-center justify-between gap-2 rounded-control border border-border bg-surface px-3 py-2 text-left text-sm transition-colors duration-150 hover:border-primary focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-primary-text disabled:cursor-not-allowed disabled:opacity-65',
      )}
    >
      <span className="flex min-w-0 items-center gap-2.5">
        {selectedOption ? (
          <>
            <span
              className={cn(
                'flex h-6 w-6 shrink-0 items-center justify-center rounded-control',
                CATEGORY_TILE_CLASSES[SelectedCategory],
              )}
            >
              <SelectedIcon className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
            </span>
            <span className="truncate font-semibold text-text">
              {selectedOption.label ?? selectedOption.value.toUpperCase()}
            </span>
            <span className="hidden truncate text-xs text-text-muted sm:inline">
              {selectedOption.descriptor ?? getFormatDescriptor(selectedOption.value)}
            </span>
          </>
        ) : (
          <span className="text-text-muted">{placeholder}</span>
        )}
      </span>
      <ChevronDown
        className="h-4 w-4 shrink-0 text-text-muted"
        strokeWidth={1.75}
        aria-hidden="true"
      />
    </button>
  );

  if (isMobile) {
    return (
      <Dialog.Root open={open} onOpenChange={handleOpenChange}>
        <Dialog.Trigger asChild>{triggerButton}</Dialog.Trigger>
        <Dialog.Portal>
          <Dialog.Overlay className="fixed inset-0 z-50 bg-black/50" />
          <Dialog.Content
            aria-label={`Choose ${label} format`}
            className="fixed inset-x-0 bottom-0 z-50 rounded-t-card border-t border-border bg-bg pb-[env(safe-area-inset-bottom)] shadow-lg outline-none"
          >
            <div className="flex items-center justify-between border-b border-border px-4 py-3">
              <Dialog.Title className="font-heading text-base font-semibold text-text">
                {label}
              </Dialog.Title>
              <Dialog.Close asChild>
                <Button type="button" variant="ghost" size="icon" aria-label="Close format picker">
                  <X className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
                </Button>
              </Dialog.Close>
            </div>
            {listContent}
          </Dialog.Content>
        </Dialog.Portal>
      </Dialog.Root>
    );
  }

  return (
    <Popover.Root open={open} onOpenChange={handleOpenChange}>
      <Popover.Trigger asChild>{triggerButton}</Popover.Trigger>
      <Popover.Portal>
        <Popover.Content
          align="start"
          sideOffset={6}
          collisionPadding={12}
          className="z-50 w-[var(--radix-popover-trigger-width)] min-w-[280px] overflow-hidden rounded-card border border-border bg-bg shadow-md outline-none"
        >
          {listContent}
        </Popover.Content>
      </Popover.Portal>
    </Popover.Root>
  );
}
