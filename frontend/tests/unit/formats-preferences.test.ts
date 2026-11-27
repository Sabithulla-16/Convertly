import { describe, expect, it, vi } from 'vitest';
import {
  getSavedTargetForSource,
  isReversePairSupported,
  saveTargetForSource,
} from '@/lib/formats/preferences';

describe('formats/preferences', () => {
  it('saves and retrieves target preference per source in localStorage', () => {
    window.localStorage.clear();
    saveTargetForSource('DOCX', 'PDF');
    expect(getSavedTargetForSource('docx')).toBe('pdf');
  });

  it('handles localStorage errors gracefully', () => {
    const spy = vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new Error('SecurityError');
    });
    expect(getSavedTargetForSource('docx')).toBeNull();
    spy.mockRestore();
  });

  it('checks reverse pair support accurately', () => {
    const formats = [
      { source: 'png', target: 'jpg', best_effort: false },
      { source: 'jpg', target: 'png', best_effort: false },
      { source: 'pptx', target: 'pdf', best_effort: false },
    ];
    expect(isReversePairSupported('png', 'jpg', formats)).toBe(true);
    expect(isReversePairSupported('pptx', 'pdf', formats)).toBe(false);
    expect(isReversePairSupported('pdf', 'pdf', formats)).toBe(false);
  });
});
