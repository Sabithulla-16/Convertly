export type MagicFormat = 'pdf' | 'png' | 'jpg' | 'gif' | 'webp' | 'heic' | 'zip';

export interface FormatMismatch {
  namedExtension: string;
  detectedFormat: string;
  message: string;
}

export interface DetectedFile {
  file: File;
  extension: string;
  sniffedFormat: MagicFormat | null;
  effectiveFormat: string;
  mismatch: FormatMismatch | null;
}

export interface FileFormatGroup {
  format: string;
  files: DetectedFile[];
  totalBytes: number;
}

const MULTI_PART_EXTENSIONS = ['tar.gz', 'tar.bz2', 'tar.xz'];

const ZIP_COMPATIBLE_EXTENSIONS = new Set([
  'zip',
  'docx',
  'xlsx',
  'pptx',
  'odt',
  'ods',
  'odp',
  'epub',
]);

const EQUIVALENT_EXTENSIONS: Record<string, string> = {
  jpeg: 'jpg',
  heif: 'heic',
};

/**
 * Extracts a lowercase file extension, handling multi-part names like `archive.tar.gz`
 * and returning `""` when no extension is present.
 */
export function detectExtension(filename: string): string {
  const lower = filename.trim().toLowerCase();
  if (!lower || lower.startsWith('.') && !lower.slice(1).includes('.')) {
    return '';
  }

  for (const multi of MULTI_PART_EXTENSIONS) {
    if (lower.endsWith(`.${multi}`)) {
      return multi;
    }
  }

  const lastDot = lower.lastIndexOf('.');
  if (lastDot <= 0 || lastDot === lower.length - 1) {
    return '';
  }

  return lower.slice(lastDot + 1);
}

async function readHeaderBytes(blob: Blob): Promise<Uint8Array> {
  const slice = blob.slice(0, 16);
  if (typeof slice.arrayBuffer === 'function') {
    const buffer = await slice.arrayBuffer();
    return new Uint8Array(buffer);
  }

  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      if (reader.result instanceof ArrayBuffer) {
        resolve(new Uint8Array(reader.result));
      } else {
        resolve(new Uint8Array());
      }
    };
    reader.onerror = () => reject(reader.error);
    reader.readAsArrayBuffer(slice);
  });
}

function matchesAscii(bytes: Uint8Array, offset: number, text: string): boolean {
  if (bytes.length < offset + text.length) return false;
  for (let i = 0; i < text.length; i++) {
    if (bytes[offset + i] !== text.charCodeAt(i)) return false;
  }
  return true;
}

/**
 * Sniffs the first ~16 bytes of a file/blob to identify common binary formats.
 */
export async function sniffMagicBytes(blob: Blob): Promise<MagicFormat | null> {
  if (blob.size === 0) return null;

  const bytes = await readHeaderBytes(blob);
  if (bytes.length < 3) return null;

  // PDF: %PDF-
  if (matchesAscii(bytes, 0, '%PDF-')) {
    return 'pdf';
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47 &&
    bytes[4] === 0x0d &&
    bytes[5] === 0x0a &&
    bytes[6] === 0x1a &&
    bytes[7] === 0x0a
  ) {
    return 'png';
  }

  // JPEG: FF D8 FF
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return 'jpg';
  }

  // GIF: GIF87a / GIF89a
  if (matchesAscii(bytes, 0, 'GIF87a') || matchesAscii(bytes, 0, 'GIF89a')) {
    return 'gif';
  }

  // WEBP: RIFF....WEBP
  if (matchesAscii(bytes, 0, 'RIFF') && matchesAscii(bytes, 8, 'WEBP')) {
    return 'webp';
  }

  // HEIC/HEIF: ....ftyp(heic|heix|mif1|msf1|hevc)
  if (
    matchesAscii(bytes, 4, 'ftyp') &&
    (matchesAscii(bytes, 8, 'heic') ||
      matchesAscii(bytes, 8, 'heix') ||
      matchesAscii(bytes, 8, 'mif1') ||
      matchesAscii(bytes, 8, 'msf1') ||
      matchesAscii(bytes, 8, 'hevc'))
  ) {
    return 'heic';
  }

  // ZIP-based containers (DOCX, XLSX, PPTX, ODT, EPUB, ZIP): PK\x03\x04
  if (bytes.length >= 4 && bytes[0] === 0x50 && bytes[1] === 0x4b && bytes[2] === 0x03 && bytes[3] === 0x04) {
    return 'zip';
  }

  return null;
}

/**
 * Detects a file's extension and magic-byte signature, flagging any mismatch
 * without blocking silently.
 */
export async function detectFileFormat(file: File): Promise<DetectedFile> {
  const rawExt = detectExtension(file.name);
  const normalizedExt = EQUIVALENT_EXTENSIONS[rawExt] ?? rawExt;
  const sniffed = await sniffMagicBytes(file);

  let mismatch: FormatMismatch | null = null;

  if (sniffed && normalizedExt) {
    const isZipOfficeMatch = sniffed === 'zip' && ZIP_COMPATIBLE_EXTENSIONS.has(normalizedExt);
    if (!isZipOfficeMatch && sniffed !== normalizedExt) {
      const targetSuggestion = sniffed === 'zip' ? 'ZIP' : sniffed.toUpperCase();
      mismatch = {
        namedExtension: rawExt,
        detectedFormat: sniffed,
        message: `This file is named .${rawExt} but looks like a ${targetSuggestion}. Convert as ${targetSuggestion}?`,
      };
    }
  }

  const effectiveFormat = normalizedExt || sniffed || '';

  return {
    file,
    extension: rawExt,
    sniffedFormat: sniffed,
    effectiveFormat,
    mismatch,
  };
}

/**
 * Groups detected files by their effective format.
 */
export function groupFilesByFormat(detectedFiles: DetectedFile[]): FileFormatGroup[] {
  const groups = new Map<string, FileFormatGroup>();

  for (const item of detectedFiles) {
    const key = item.effectiveFormat || 'unknown';
    const existing = groups.get(key);
    if (existing) {
      existing.files.push(item);
      existing.totalBytes += item.file.size;
    } else {
      groups.set(key, {
        format: key,
        files: [item],
        totalBytes: item.file.size,
      });
    }
  }

  return Array.from(groups.values());
}
