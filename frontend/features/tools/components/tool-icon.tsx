import {
  Braces,
  Combine,
  FileCode,
  FileImage,
  FileOutput,
  FileText,
  FileType,
  Image as ImageIcon,
  Lock,
  Minimize2,
  Presentation,
  RotateCw,
  Scaling,
  Shapes,
  Sheet,
  Smartphone,
  Split,
  Table,
  type LucideIcon,
} from 'lucide-react';
import type { ConverterCategory } from '@/features/converter/types';
import type { ToolIconName } from '@/lib/tools';
import { cn } from '@/lib/utils';

const ICON_MAP: Record<ToolIconName, LucideIcon> = {
  Presentation,
  FileText,
  FileType,
  Sheet,
  Table,
  Braces,
  Combine,
  Split,
  Minimize2,
  RotateCw,
  FileOutput,
  FileImage,
  Lock,
  Image: ImageIcon,
  Smartphone,
  Shapes,
  Scaling,
  FileCode,
};

const CATEGORY_TILE_CLASSES: Record<ConverterCategory, string> = {
  documents: 'bg-category-documents-tint text-category-documents',
  spreadsheets: 'bg-category-spreadsheets-tint text-category-spreadsheets',
  presentations: 'bg-category-presentations-tint text-category-presentations',
  pdf: 'bg-category-pdf-tint text-category-pdf',
  images: 'bg-category-images-tint text-category-images',
  text: 'bg-category-text-tint text-category-text',
};

export interface ToolIconTileProps {
  icon: ToolIconName;
  category: ConverterCategory;
}

export function ToolIconTile({ icon, category }: ToolIconTileProps) {
  const IconComponent = ICON_MAP[icon] ?? FileText;
  return (
    <span
      className={cn(
        'flex h-10 w-10 shrink-0 items-center justify-center rounded-control',
        CATEGORY_TILE_CLASSES[category],
      )}
    >
      <IconComponent className="h-5 w-5" strokeWidth={1.75} aria-hidden="true" />
    </span>
  );
}
