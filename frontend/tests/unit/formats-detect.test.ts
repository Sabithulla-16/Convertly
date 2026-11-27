import { describe, expect, it } from 'vitest';
import {
  detectExtension,
  detectFileFormat,
  groupFilesByFormat,
  sniffMagicBytes,
} from '@/lib/formats/detect';

describe('detectExtension', () => {
  it('handles case-insensitive, multi-part, and extensionless filenames', () => {
    expect(detectExtension('Report.DOCX')).toBe('docx');
    expect(detectExtension('archive.tar.gz')).toBe('tar.gz');
    expect(detectExtension('README')).toBe('');
    expect(detectExtension('.gitignore')).toBe('');
  });
});

describe('sniffMagicBytes', () => {
  it('identifies PDF, PNG, JPEG, GIF, WEBP, HEIC, and ZIP-based Office files', async () => {
    const pdf = new File([new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e, 0x34])], 'a.bin');
    expect(await sniffMagicBytes(pdf)).toBe('pdf');

    const png = new File(
      [new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])],
      'a.bin',
    );
    expect(await sniffMagicBytes(png)).toBe('png');

    const jpg = new File([new Uint8Array([0xff, 0xd8, 0xff, 0xe0])], 'a.bin');
    expect(await sniffMagicBytes(jpg)).toBe('jpg');

    const gif = new File([new TextEncoder().encode('GIF89a...')], 'a.bin');
    expect(await sniffMagicBytes(gif)).toBe('gif');

    const webp = new File([new TextEncoder().encode('RIFF1234WEBP')], 'a.bin');
    expect(await sniffMagicBytes(webp)).toBe('webp');

    const heic = new File(
      [new Uint8Array([0x00, 0x00, 0x00, 0x18, ...new TextEncoder().encode('ftypheic')])],
      'a.bin',
    );
    expect(await sniffMagicBytes(heic)).toBe('heic');

    const zip = new File([new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0x14])], 'a.bin');
    expect(await sniffMagicBytes(zip)).toBe('zip');
  });
});

describe('detectFileFormat', () => {
  it('flags mismatch when .jpg contains PNG magic bytes', async () => {
    const disguised = new File(
      [new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])],
      'photo.jpg',
    );
    const detected = await detectFileFormat(disguised);
    expect(detected.mismatch).not.toBeNull();
    expect(detected.mismatch?.message).toBe(
      'This file is named .jpg but looks like a PNG. Convert as PNG?',
    );
  });

  it('does not flag mismatch for ZIP-based .docx files', async () => {
    const docx = new File([new Uint8Array([0x50, 0x4b, 0x03, 0x04, 0x14])], 'doc.docx');
    const detected = await detectFileFormat(docx);
    expect(detected.mismatch).toBeNull();
    expect(detected.effectiveFormat).toBe('docx');
  });
});

describe('groupFilesByFormat', () => {
  it('groups mixed files by effectiveFormat', async () => {
    const f1 = await detectFileFormat(new File(['1'], 'a.png'));
    const f2 = await detectFileFormat(new File(['22'], 'b.png'));
    const f3 = await detectFileFormat(new File(['333'], 'c.docx'));

    const groups = groupFilesByFormat([f1, f2, f3]);
    expect(groups).toHaveLength(2);
    expect(groups[0]).toMatchObject({ format: 'png', totalBytes: 3 });
    expect(groups[1]).toMatchObject({ format: 'docx', totalBytes: 3 });
  });
});
