'use client';

import { useQuery } from '@tanstack/react-query';
import { apiClient } from '@/lib/api/client';
import type { FormatPair } from '@/lib/validation/api-schemas';

export const FORMATS_QUERY_KEY = ['formats'] as const;

/**
 * Fetches supported `(source, target)` conversion pairs from `GET /formats`.
 */
export function useFormats() {
  return useQuery<FormatPair[]>({
    queryKey: FORMATS_QUERY_KEY,
    queryFn: ({ signal }) => apiClient.getFormats({ signal }),
    staleTime: 5 * 60_000,
    retry: 2,
  });
}

/**
 * Returns unique valid target format strings for a given source extension.
 */
export function getValidTargetsForSource(formats: FormatPair[], sourceExt: string): FormatPair[] {
  if (!sourceExt) return [];
  const normalized = sourceExt.toLowerCase();
  const seen = new Set<string>();
  const matches: FormatPair[] = [];

  for (const pair of formats) {
    if (pair.source.toLowerCase() === normalized) {
      const target = pair.target.toLowerCase();
      if (!seen.has(target)) {
        seen.add(target);
        matches.push(pair);
      }
    }
  }

  return matches;
}
