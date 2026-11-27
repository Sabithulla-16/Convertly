'use client';

import { useEffect, useState } from 'react';

/**
 * Subscribes to a CSS media query on the client (defaults to false during SSR).
 */
export function useMediaQuery(query: string): boolean {
  const [matches, setMatches] = useState(false);

  useEffect(() => {
    if (typeof window === 'undefined' || typeof window.matchMedia !== 'function') {
      return;
    }
    const media = window.matchMedia(query);
    setMatches(media.matches);

    const listener = (event: MediaQueryListEvent) => setMatches(event.matches);
    media.addEventListener('change', listener);
    return () => media.removeEventListener('change', listener);
  }, [query]);

  return matches;
}

/**
 * Returns true when viewport width is below the Tailwind `sm` breakpoint (640px).
 */
export function useIsMobile(): boolean {
  return useMediaQuery('(max-width: 639px)');
}
