import {
  FileCode,
  FileImage,
  FileSpreadsheet,
  FileText,
  Presentation,
  type LucideIcon,
} from 'lucide-react';
import type { ConverterCategory } from '@/features/converter/types';
import { formatBytes } from '@/features/converter/validation';
import { getCategoryForFormat, getCategoryLabelForFormat } from '@/lib/formats/targets';
import { cn } from '@/lib/utils';

const CATEGORY_ICON: Record<ConverterCategory, LucideIcon> = {
  documents: FileText,
  spreadsheets: FileSpreadsheet,
  presentations: Presentation,
  pdf: FileText,
  images: FileImage,
  text: FileCode,
};

const CATEGORY_CHIP_CLASSES: Record<ConverterCategory, string> = {
  documents: 'bg-category-documents-tint text-category-documents',
  spreadsheets: 'bg-category-spreadsheets-tint text-category-spreadsheets',
  presentations: 'bg-category-presentations-tint text-category-presentations',
  pdf: 'bg-category-pdf-tint text-category-pdf',
  images: 'bg-category-images-tint text-category-images',
  text: 'bg-category-text-tint text-category-text',
};

export interface FormatChipProps {
  format: string;
  sizeBytes: number;
}

export function FormatChip({ format, sizeBytes }: FormatChipProps) {
  const category = getCategoryForFormat(format);
  const categoryLabel = getCategoryLabelForFormat(format);
  const Icon = CATEGORY_ICON[category];
  const displayFormat = format ? format.toUpperCase() : 'UNKNOWN';

  return (
    <span
      className={cn(
        'inline-flex items-center gap-1.5 rounded-pill px-2.5 py-0.5 text-xs font-medium',
        CATEGORY_CHIP_CLASSES[category],
      )}
    >
      <Icon className="h-3.5 w-3.5 shrink-0" strokeWidth={1.75} aria-hidden="true" />
      <span>
        {displayFormat} · {categoryLabel} ·{' '}
        <span className="font-mono tabular-nums">{formatBytes(sizeBytes)}</span>
      </span>
    </span>
  );
}
