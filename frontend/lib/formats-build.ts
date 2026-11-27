import { env } from '@/lib/env';
import { TOOLS_CATALOG } from '@/lib/tools';
import { formatsResponseSchema, type FormatPair } from '@/lib/validation/api-schemas';

export interface ConversionPairSlug {
  pair: string;
  source: string;
  target: string;
  bestEffort: boolean;
  maxSizeMb: number;
}

/**
 * Fetches supported conversion pairs from `/formats` at build time,
 * falling back to the local tools catalog when the API is unreachable during build.
 */
export async function getSupportedPairsForBuild(): Promise<ConversionPairSlug[]> {
  let apiFormats: FormatPair[] = [];

  try {
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), 3000);
    const res = await fetch(`${env.apiUrl}/formats`, {
      signal: controller.signal,
      next: { revalidate: 3600 },
    });
    clearTimeout(timeoutId);

    if (res.ok) {
      const json: unknown = await res.json();
      const parsed = formatsResponseSchema.safeParse(json);
      if (parsed.success) {
        apiFormats = parsed.data;
      }
    }
  } catch {
    // Backend may be offline during static build; fall back to catalog pairs.
  }

  const map = new Map<string, ConversionPairSlug>();

  for (const tool of TOOLS_CATALOG) {
    if (tool.source && tool.target) {
      const source = tool.source.toLowerCase();
      const target = tool.target.toLowerCase();
      const pair = `${source}-to-${target}`;
      map.set(pair, {
        pair,
        source,
        target,
        bestEffort: Boolean(tool.bestEffort),
        maxSizeMb: tool.maxSizeMb ?? 50,
      });
    }
  }

  for (const fmt of apiFormats) {
    const source = fmt.source.toLowerCase();
    const target = fmt.target.toLowerCase();
    const pair = `${source}-to-${target}`;
    map.set(pair, {
      pair,
      source,
      target,
      bestEffort: Boolean(fmt.best_effort),
      maxSizeMb: fmt.max_size_mb ?? 50,
    });
  }

  return Array.from(map.values());
}

export function parsePairSlug(pair: string): { source: string; target: string } | null {
  const parts = pair.toLowerCase().split('-to-');
  if (parts.length !== 2 || !parts[0] || !parts[1]) {
    return null;
  }
  return { source: parts[0], target: parts[1] };
}
