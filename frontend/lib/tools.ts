import type { ConverterCategory } from '@/features/converter/types';

export type ToolIconName =
  | 'Presentation'
  | 'FileText'
  | 'FileType'
  | 'Sheet'
  | 'Table'
  | 'Braces'
  | 'Combine'
  | 'Split'
  | 'Minimize2'
  | 'RotateCw'
  | 'FileOutput'
  | 'FileImage'
  | 'Lock'
  | 'Image'
  | 'Smartphone'
  | 'Shapes'
  | 'Scaling'
  | 'FileCode';

export interface ToolMetadata {
  id: string;
  name: string;
  description: string;
  category: ConverterCategory;
  icon: ToolIconName;
  href: string;
  source?: string;
  target?: string;
  allowedSources?: string[];
  allowedTargets?: string[];
  maxSizeMb?: number;
  bestEffort?: boolean;
}

export const CATEGORY_LABELS: Record<ConverterCategory | 'all', string> = {
  all: 'All',
  documents: 'Documents',
  spreadsheets: 'Spreadsheets',
  presentations: 'Presentations',
  pdf: 'PDF tools',
  images: 'Images',
  text: 'Text and markup',
};

export const CATEGORY_ORDER: Array<ConverterCategory | 'all'> = [
  'all',
  'documents',
  'spreadsheets',
  'presentations',
  'pdf',
  'images',
  'text',
];

export const TOOLS_CATALOG: ToolMetadata[] = [
  {
    id: 'ppt-to-pdf',
    name: 'PPT to PDF',
    description: 'Turn PowerPoint slides into a shareable PDF.',
    category: 'presentations',
    icon: 'Presentation',
    href: '/convert/pptx-to-pdf',
    source: 'pptx',
    target: 'pdf',
    maxSizeMb: 15,
  },
  {
    id: 'ppt-to-docx',
    name: 'PPT to DOCX',
    description: 'Move slide text and images into an editable Word file.',
    category: 'presentations',
    icon: 'FileText',
    href: '/convert/pptx-to-docx',
    source: 'pptx',
    target: 'docx',
    maxSizeMb: 15,
    bestEffort: true,
  },
  {
    id: 'docx-to-pdf',
    name: 'DOC / DOCX to PDF',
    description: 'Convert Word documents to PDF and keep the layout.',
    category: 'documents',
    icon: 'FileText',
    href: '/convert/docx-to-pdf',
    source: 'docx',
    target: 'pdf',
    maxSizeMb: 15,
  },
  {
    id: 'docx-to-odt',
    name: 'DOCX to ODT / RTF / TXT',
    description: 'Save Word files in other document formats.',
    category: 'documents',
    icon: 'FileType',
    href: '/convert/docx-to-odt',
    source: 'docx',
    target: 'odt',
    allowedSources: ['docx'],
    allowedTargets: ['odt', 'rtf', 'txt', 'html'],
    maxSizeMb: 15,
  },
  {
    id: 'xlsx-to-pdf',
    name: 'XLS / XLSX to PDF',
    description: 'Print-ready PDFs from Excel spreadsheets.',
    category: 'spreadsheets',
    icon: 'Sheet',
    href: '/convert/xlsx-to-pdf',
    source: 'xlsx',
    target: 'pdf',
    maxSizeMb: 15,
  },
  {
    id: 'xlsx-to-csv',
    name: 'XLSX to CSV / CSV to XLSX',
    description: 'Switch between Excel and plain CSV data.',
    category: 'spreadsheets',
    icon: 'Table',
    href: '/convert/xlsx-to-csv',
    source: 'xlsx',
    target: 'csv',
    allowedSources: ['xlsx', 'xls', 'ods', 'csv'],
    allowedTargets: ['csv', 'xlsx', 'ods'],
    maxSizeMb: 15,
  },
  {
    id: 'json-to-yaml',
    name: 'JSON / XML / YAML converter',
    description: 'Convert structured data between common formats.',
    category: 'spreadsheets',
    icon: 'Braces',
    href: '/convert/json-to-yaml',
    source: 'json',
    target: 'yaml',
    allowedSources: ['json', 'xml', 'yaml', 'yml'],
    allowedTargets: ['json', 'xml', 'yaml'],
    maxSizeMb: 50,
  },
  {
    id: 'merge-pdf',
    name: 'Merge PDF',
    description: 'Join several PDFs into one, in the order you choose.',
    category: 'pdf',
    icon: 'Combine',
    href: '/merge-pdf',
    source: 'pdf',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'split-pdf',
    name: 'Split PDF',
    description: 'Pull pages or page ranges out of a PDF.',
    category: 'pdf',
    icon: 'Split',
    href: '/split-pdf',
    source: 'pdf',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'compress-pdf',
    name: 'Compress PDF',
    description: 'Reduce PDF file size for email and uploads.',
    category: 'pdf',
    icon: 'Minimize2',
    href: '/compress-pdf',
    source: 'pdf',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'rotate-pdf',
    name: 'Rotate PDF',
    description: 'Fix sideways or upside-down pages.',
    category: 'pdf',
    icon: 'RotateCw',
    href: '/rotate-pdf',
    source: 'pdf',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'pdf-to-docx',
    name: 'PDF to Word',
    description: 'Get an editable DOCX from a PDF.',
    category: 'pdf',
    icon: 'FileOutput',
    href: '/convert/pdf-to-docx',
    source: 'pdf',
    target: 'docx',
    maxSizeMb: 50,
    bestEffort: true,
  },
  {
    id: 'pdf-to-jpg',
    name: 'PDF to JPG / PNG',
    description: 'Export each PDF page as an image.',
    category: 'pdf',
    icon: 'FileImage',
    href: '/convert/pdf-to-jpg',
    source: 'pdf',
    target: 'jpg',
    allowedSources: ['pdf'],
    allowedTargets: ['jpg', 'png', 'webp'],
    maxSizeMb: 50,
  },
  {
    id: 'pdf-to-txt',
    name: 'PDF to Text',
    description: 'Extract the text from a PDF.',
    category: 'pdf',
    icon: 'FileText',
    href: '/convert/pdf-to-txt',
    source: 'pdf',
    target: 'txt',
    maxSizeMb: 50,
  },
  {
    id: 'protect-pdf',
    name: 'Protect / Unlock PDF',
    description: 'Add or remove a PDF password.',
    category: 'pdf',
    icon: 'Lock',
    href: '/protect-pdf',
    source: 'pdf',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'images-to-pdf',
    name: 'Images to PDF',
    description: 'Combine photos into one PDF, in your order.',
    category: 'images',
    icon: 'FileImage',
    href: '/images-to-pdf',
    source: 'png',
    target: 'pdf',
    maxSizeMb: 50,
  },
  {
    id: 'png-to-jpg',
    name: 'JPG / PNG / WEBP converter',
    description: 'Convert between common photo formats.',
    category: 'images',
    icon: 'Image',
    href: '/convert/png-to-jpg',
    source: 'png',
    target: 'jpg',
    allowedSources: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'tiff', 'ico', 'avif'],
    allowedTargets: ['jpg', 'png', 'webp', 'gif', 'bmp', 'tiff', 'ico', 'avif'],
    maxSizeMb: 50,
  },
  {
    id: 'heic-to-jpg',
    name: 'HEIC to JPG',
    description: 'Open iPhone photos anywhere.',
    category: 'images',
    icon: 'Smartphone',
    href: '/convert/heic-to-jpg',
    source: 'heic',
    target: 'jpg',
    maxSizeMb: 50,
  },
  {
    id: 'svg-to-png',
    name: 'SVG to PNG',
    description: 'Render vector graphics as images.',
    category: 'images',
    icon: 'Shapes',
    href: '/convert/svg-to-png',
    source: 'svg',
    target: 'png',
    maxSizeMb: 50,
  },
  {
    id: 'resize-image',
    name: 'Resize / Compress image',
    description: 'Make photos smaller in pixels or file size.',
    category: 'images',
    icon: 'Scaling',
    href: '/convert/jpg-to-webp',
    source: 'jpg',
    target: 'webp',
    allowedSources: ['jpg', 'jpeg', 'png', 'webp', 'avif', 'heic', 'heif'],
    allowedTargets: ['jpg', 'png', 'webp', 'avif'],
    maxSizeMb: 50,
  },
  {
    id: 'md-to-html',
    name: 'Markdown / HTML / EPUB',
    description: 'Convert between Markdown, HTML, EPUB and Word.',
    category: 'text',
    icon: 'FileCode',
    href: '/convert/md-to-html',
    source: 'md',
    target: 'html',
    allowedSources: ['md', 'html', 'epub', 'tex'],
    allowedTargets: ['md', 'html', 'epub', 'docx', 'odt', 'rtf', 'txt'],
    maxSizeMb: 50,
  },
];

export function getRelatedTools(currentId: string, category: ConverterCategory, limit = 4): ToolMetadata[] {
  const sameCategory = TOOLS_CATALOG.filter((t) => t.id !== currentId && t.category === category);
  if (sameCategory.length >= limit) {
    return sameCategory.slice(0, limit);
  }
  const others = TOOLS_CATALOG.filter((t) => t.id !== currentId && t.category !== category);
  return [...sameCategory, ...others].slice(0, limit);
}
