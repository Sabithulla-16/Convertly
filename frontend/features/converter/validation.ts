import type { FormatPair } from '@/lib/validation/api-schemas';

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

const DEFAULT_OFFICE_MAX_MB = 15;
const DEFAULT_MAX_MB = 50;
const BYTES_PER_MB = 1024 * 1024;

export function getFileExtension(filename: string): string {
  const parts = filename.toLowerCase().trim().split('.');
  if (parts.length < 2) return '';
  return parts[parts.length - 1] ?? '';
}

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes < 0) return '0 B';
  if (bytes < 1024) return `${bytes} B`;
  const kb = bytes / 1024;
  if (kb < 1024) return `${kb.toFixed(1)} KB`;
  const mb = kb / 1024;
  return `${mb.toFixed(2)} MB`;
}

export function formatExpiryCountdown(
  expiresAtIso: string | null | undefined,
  nowMs = Date.now(),
): string {
  if (!expiresAtIso) return 'within 24 hours';
  const targetMs = Date.parse(expiresAtIso);
  if (Number.isNaN(targetMs)) return 'within 24 hours';

  const diffMs = targetMs - nowMs;
  if (diffMs <= 0) return 'expired';

  const totalMinutes = Math.floor(diffMs / 60_000);
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;

  if (hours > 0) {
    return `${hours}h ${minutes}m`;
  }
  return `${Math.max(1, minutes)}m`;
}

export function getMaxSizeMbForPair(ext: string, pair?: FormatPair): number {
  if (pair?.max_size_mb) return pair.max_size_mb;
  if (pair?.max_size_bytes) return Math.round(pair.max_size_bytes / BYTES_PER_MB);
  return OFFICE_EXTENSIONS.has(ext.toLowerCase()) ? DEFAULT_OFFICE_MAX_MB : DEFAULT_MAX_MB;
}

export interface ValidationInput {
  files: File[];
  targetFormat: string;
  formats: FormatPair[];
  allowMultiFile?: boolean;
}

export type ValidationResult =
  | { valid: true; matchedPair?: FormatPair }
  | { valid: false; message: string };

/**
 * Validates selected files against extension, size limits, and supported /formats pairs.
 */
export function validateSelectedFiles({
  files,
  targetFormat,
  formats,
  allowMultiFile = false,
}: ValidationInput): ValidationResult {
  if (files.length === 0) {
    return { valid: false, message: 'Select at least one file to convert.' };
  }

  if (!allowMultiFile && files.length > 1) {
    return {
      valid: false,
      message: 'Only one file can be converted at a time for this format.',
    };
  }

  if (!targetFormat) {
    return { valid: false, message: 'Choose a target format before starting.' };
  }

  let matchedPair: FormatPair | undefined;

  for (const file of files) {
    const ext = getFileExtension(file.name);
    if (!ext) {
      return {
        valid: false,
        message: `"${file.name}" does not have a file extension.`,
      };
    }

    if (file.size === 0) {
      return {
        valid: false,
        message: `"${file.name}" is empty (0 bytes).`,
      };
    }

    const pair = formats.find(
      (f) => f.source.toLowerCase() === ext && f.target.toLowerCase() === targetFormat.toLowerCase(),
    );

    if (formats.length > 0 && !pair) {
      return {
        valid: false,
        message: `Converting ${ext.toUpperCase()} to ${targetFormat.toUpperCase()} is not supported.`,
      };
    }

    if (!matchedPair && pair) {
      matchedPair = pair;
    }

    const maxMb = getMaxSizeMbForPair(ext, pair);
    const maxBytes = pair?.max_size_bytes ?? maxMb * BYTES_PER_MB;

    if (file.size > maxBytes) {
      return {
        valid: false,
        message: `${ext.toUpperCase()} files must be under ${maxMb} MB.`,
      };
    }
  }

  return { valid: true, matchedPair };
}
