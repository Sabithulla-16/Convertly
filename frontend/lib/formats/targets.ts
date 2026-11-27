import type { ConverterCategory } from '@/features/converter/types';
import { TOOLS_CATALOG } from '@/lib/tools';
import type { FormatPair } from '@/lib/validation/api-schemas';

const BYTES_PER_MB = 1024 * 1024;

const OFFICE_EXTENSIONS = new Set([
  'doc',
  'docx',
  'ppt',
  'pptx',
  'xls',
  'xlsx',
  'odt',
  'ods',
  'odp',
  'rtf',
]);

export const FORMAT_CATEGORY_MAP: Record<string, ConverterCategory> = {
  doc: 'documents',
  docx: 'documents',
  odt: 'documents',
  rtf: 'documents',
  txt: 'text',
  md: 'text',
  html: 'text',
  epub: 'text',
  tex: 'text',
  xls: 'spreadsheets',
  xlsx: 'spreadsheets',
  ods: 'spreadsheets',
  csv: 'spreadsheets',
  json: 'spreadsheets',
  xml: 'spreadsheets',
  yaml: 'spreadsheets',
  yml: 'spreadsheets',
  ppt: 'presentations',
  pptx: 'presentations',
  odp: 'presentations',
  pdf: 'pdf',
  zip: 'pdf',
  png: 'images',
  jpg: 'images',
  jpeg: 'images',
  webp: 'images',
  gif: 'images',
  heic: 'images',
  heif: 'images',
  bmp: 'images',
  ico: 'images',
  tiff: 'images',
  svg: 'images',
  avif: 'images',
};

export const FORMAT_CATEGORY_LABELS: Record<ConverterCategory, string> = {
  documents: 'Document',
  spreadsheets: 'Spreadsheet / Data',
  presentations: 'Presentation',
  pdf: 'PDF',
  images: 'Image',
  text: 'Text / Markup',
};

export const FORMAT_DESCRIPTORS: Record<string, string> = {
  doc: 'Legacy Word document',
  docx: 'Word document',
  odt: 'OpenDocument text',
  rtf: 'Rich text document',
  txt: 'Plain text',
  md: 'Markdown document',
  html: 'Web page (HTML)',
  epub: 'EPUB e-book',
  tex: 'LaTeX document',
  xls: 'Legacy Excel sheet',
  xlsx: 'Excel spreadsheet',
  ods: 'OpenDocument sheet',
  csv: 'Comma-separated values',
  json: 'JSON data',
  xml: 'XML data',
  yaml: 'YAML config',
  yml: 'YAML config',
  ppt: 'Legacy PowerPoint',
  pptx: 'PowerPoint slides',
  odp: 'OpenDocument slides',
  pdf: 'PDF document',
  zip: 'ZIP archive',
  png: 'PNG image',
  jpg: 'JPEG image',
  jpeg: 'JPEG image',
  webp: 'WebP image',
  gif: 'GIF image',
  heic: 'Apple HEIC photo',
  heif: 'HEIF image',
  bmp: 'Bitmap image',
  ico: 'Windows icon',
  tiff: 'TIFF image',
  svg: 'Vector graphic (SVG)',
  avif: 'AVIF image',
};

export function getFormatDescriptor(ext: string): string {
  return FORMAT_DESCRIPTORS[ext.toLowerCase()] ?? `${ext.toUpperCase()} file`;
}

/**
 * Truncates a long filename in the middle so the extension remains visible.
 */
export function truncateMiddle(filename: string, maxLength = 36): string {
  if (filename.length <= maxLength) return filename;
  const lastDot = filename.lastIndexOf('.');
  const ext = lastDot > 0 ? filename.slice(lastDot) : '';
  const base = lastDot > 0 ? filename.slice(0, lastDot) : filename;
  const available = Math.max(6, maxLength - ext.length - 1);
  const head = Math.ceil(available * 0.65);
  const tail = Math.floor(available * 0.35);
  return `${base.slice(0, head)}…${tail > 0 ? base.slice(-tail) : ''}${ext}`;
}

const PAGE_RANGE_REGEX = /^\d+(\s*-\s*\d+)?(\s*,\s*\d+(\s*-\s*\d+)?)*$/;

export interface OptionsValidationResult {
  qualityError?: string;
  pageRangeError?: string;
  valid: boolean;
}

/**
 * Validates conversion options (image quality 1-100 and PDF page ranges).
 */
export function validateConversionOptions(options: {
  quality?: number;
  pageRange?: string;
}): OptionsValidationResult {
  let qualityError: string | undefined;
  let pageRangeError: string | undefined;

  if (options.quality !== undefined && (options.quality < 1 || options.quality > 100 || !Number.isInteger(options.quality))) {
    qualityError = 'Quality must be a whole number between 1 and 100.';
  }

  const trimmedRange = options.pageRange?.trim();
  if (trimmedRange && !PAGE_RANGE_REGEX.test(trimmedRange)) {
    pageRangeError = 'Use page numbers or ranges like 1-3, 5.';
  }

  return {
    qualityError,
    pageRangeError,
    valid: !qualityError && !pageRangeError,
  };
}

/**
 * Static fallback format pairs derived from the tools catalog so detection and
 * target lookup work even before `/formats` resolves or when offline.
 */
export const STATIC_FORMAT_PAIRS: FormatPair[] = (() => {
  const seen = new Set<string>();
  const pairs: FormatPair[] = [];

  for (const tool of TOOLS_CATALOG) {
    if (!tool.source || !tool.target) continue;
    const key = `${tool.source}-${tool.target}`;
    if (seen.has(key)) continue;
    seen.add(key);
    pairs.push({
      source: tool.source,
      target: tool.target,
      best_effort: Boolean(tool.bestEffort),
      max_size_mb: tool.maxSizeMb ?? 50,
    });
  }

  return pairs;
})();

export function getCategoryForFormat(ext: string): ConverterCategory {
  return FORMAT_CATEGORY_MAP[ext.toLowerCase()] ?? 'documents';
}

export function getCategoryLabelForFormat(ext: string): string {
  const category = getCategoryForFormat(ext);
  return FORMAT_CATEGORY_LABELS[category];
}

export function resolveFormatsList(apiFormats?: FormatPair[]): FormatPair[] {
  return apiFormats && apiFormats.length > 0 ? apiFormats : STATIC_FORMAT_PAIRS;
}

/**
 * Returns valid target FormatPairs for a given source extension.
 */
export function getValidTargets(sourceExt: string, formats: FormatPair[]): FormatPair[] {
  if (!sourceExt) return [];
  const normalized = sourceExt.toLowerCase();
  const seen = new Set<string>();
  const result: FormatPair[] = [];

  for (const pair of formats) {
    if (pair.source.toLowerCase() === normalized) {
      const target = pair.target.toLowerCase();
      if (!seen.has(target)) {
        seen.add(target);
        result.push(pair);
      }
    }
  }

  return result;
}

/**
 * Checks whether a source format is supported at all in the formats list.
 */
export function isSourceSupported(sourceExt: string, formats: FormatPair[]): boolean {
  return getValidTargets(sourceExt, formats).length > 0;
}

function levenshtein(a: string, b: string): number {
  const dp: number[][] = Array.from({ length: a.length + 1 }, () =>
    Array(b.length + 1).fill(0),
  );
  for (let i = 0; i <= a.length; i++) dp[i]![0] = i;
  for (let j = 0; j <= b.length; j++) dp[0]![j] = j;

  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      dp[i]![j] = Math.min(
        dp[i - 1]![j]! + 1,
        dp[i]![j - 1]! + 1,
        dp[i - 1]![j - 1]! + cost,
      );
    }
  }
  return dp[a.length]![b.length]!;
}

/**
 * Suggests closest supported source formats when a user drops an unsupported extension.
 */
export function getClosestSupportedFormats(
  unknownExt: string,
  formats: FormatPair[],
  limit = 4,
): string[] {
  const uniqueSources = Array.from(new Set(formats.map((f) => f.source.toLowerCase())));
  const query = unknownExt.toLowerCase();
  if (!query) {
    return uniqueSources.slice(0, limit);
  }

  return uniqueSources
    .map((src) => ({
      src,
      score:
        (src.startsWith(query[0] ?? '') ? -1 : 0) +
        levenshtein(query, src),
    }))
    .sort((a, b) => a.score - b.score)
    .slice(0, limit)
    .map((item) => item.src);
}

export function getMaxSizeMb(ext: string, pair?: FormatPair): number {
  if (pair?.max_size_mb) return pair.max_size_mb;
  if (pair?.max_size_bytes) return Math.round(pair.max_size_bytes / BYTES_PER_MB);
  return OFFICE_EXTENSIONS.has(ext.toLowerCase()) ? 15 : 50;
}

export interface FileLimitCheckResult {
  valid: boolean;
  message?: string;
}

/**
 * Checks per-type file size limits immediately upon selection and formats
 * user-facing messages with both the limit and actual file size.
 */
export function checkFileSizeLimit(
  file: File,
  ext: string,
  formats: FormatPair[],
  targetFormat?: string,
): FileLimitCheckResult {
  if (file.size === 0) {
    return {
      valid: false,
      message: `"${file.name}" is empty (0 bytes). Choose a non-empty file.`,
    };
  }

  const pair = targetFormat
    ? formats.find(
        (f) =>
          f.source.toLowerCase() === ext.toLowerCase() &&
          f.target.toLowerCase() === targetFormat.toLowerCase(),
      )
    : formats.find((f) => f.source.toLowerCase() === ext.toLowerCase());

  const maxMb = getMaxSizeMb(ext, pair);
  const maxBytes = pair?.max_size_bytes ?? maxMb * BYTES_PER_MB;

  if (file.size > maxBytes) {
    const actualMb = (file.size / BYTES_PER_MB).toFixed(1);
    return {
      valid: false,
      message: `${ext.toUpperCase()} files must be under ${maxMb} MB. Yours is ${actualMb} MB.`,
    };
  }

  return { valid: true };
}
