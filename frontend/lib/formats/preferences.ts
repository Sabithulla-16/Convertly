import type { FormatPair } from '@/lib/validation/api-schemas';

const TARGET_PREFS_KEY = 'convertly.targetPrefs.v1';

/**
 * Reads the last chosen target format for a given source format from localStorage.
 */
export function getSavedTargetForSource(source: string): string | null {
  if (typeof window === 'undefined' || !source) return null;
  try {
    const raw = window.localStorage.getItem(TARGET_PREFS_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as Record<string, unknown>;
    const val = parsed[source.toLowerCase()];
    return typeof val === 'string' && val.length > 0 ? val.toLowerCase() : null;
  } catch {
    return null;
  }
}

/**
 * Persists the user's chosen target format for a given source format in localStorage.
 */
export function saveTargetForSource(source: string, target: string): void {
  if (typeof window === 'undefined' || !source || !target) return;
  try {
    const raw = window.localStorage.getItem(TARGET_PREFS_KEY);
    const parsed = raw ? (JSON.parse(raw) as Record<string, string>) : {};
    parsed[source.toLowerCase()] = target.toLowerCase();
    window.localStorage.setItem(TARGET_PREFS_KEY, JSON.stringify(parsed));
  } catch {
    // Ignore storage quota or private-browsing access errors.
  }
}

/**
 * Returns true if the reverse `(target -> source)` pair is supported.
 */
export function isReversePairSupported(
  source: string,
  target: string,
  formats: FormatPair[],
): boolean {
  if (!source || !target || source.toLowerCase() === target.toLowerCase()) {
    return false;
  }
  const src = source.toLowerCase();
  const tgt = target.toLowerCase();
  return formats.some(
    (f) => f.source.toLowerCase() === tgt && f.target.toLowerCase() === src,
  );
}
