import { describe, expect, it } from 'vitest';
import {
  checkFileSizeLimit,
  getClosestSupportedFormats,
  getValidTargets,
  STATIC_FORMAT_PAIRS,
  truncateMiddle,
  validateConversionOptions,
} from '@/lib/formats/targets';

describe('formats/targets', () => {
  it('computes valid targets from formats list', () => {
    const targets = getValidTargets('pptx', STATIC_FORMAT_PAIRS);
    expect(targets.map((t) => t.target)).toContain('pdf');
    expect(targets.map((t) => t.target)).toContain('docx');
  });

  it('suggests closest supported formats for unknown extensions', () => {
    const suggestions = getClosestSupportedFormats('docm', STATIC_FORMAT_PAIRS, 3);
    expect(suggestions).toContain('docx');
  });

  it('reports specific per-type limit with actual file size', () => {
    const bigPptx = new File(['x'], 'slides.pptx');
    Object.defineProperty(bigPptx, 'size', { value: Math.round(22.4 * 1024 * 1024) });

    const check = checkFileSizeLimit(bigPptx, 'pptx', STATIC_FORMAT_PAIRS, 'pdf');
    expect(check).toEqual({
      valid: false,
      message: 'PPTX files must be under 15 MB. Yours is 22.4 MB.',
    });
  });

  it('truncates long filenames in the middle while keeping extension visible', () => {
    const longName = 'quarterly-financial-summary-2026-final-approved-v2.docx';
    const truncated = truncateMiddle(longName, 28);
    expect(truncated.endsWith('.docx')).toBe(true);
    expect(truncated).toContain('…');
    expect(truncated.length).toBeLessThanOrEqual(28);
  });

  it('validates image quality and PDF page ranges', () => {
    expect(validateConversionOptions({ quality: 85, pageRange: '1-3, 5' }).valid).toBe(true);
    expect(validateConversionOptions({ quality: 120 }).qualityError).toMatch(/1 and 100/);
    expect(validateConversionOptions({ pageRange: 'abc' }).pageRangeError).toMatch(/1-3, 5/);
  });
});
