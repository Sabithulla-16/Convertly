import type { MetadataRoute } from 'next';
import { env } from '@/lib/env';
import { getSupportedPairsForBuild } from '@/lib/formats-build';
import { TOOLS_CATALOG } from '@/lib/tools';

export default async function sitemap(): Promise<MetadataRoute.Sitemap> {
  const baseUrl = env.siteUrl;
  const now = new Date();

  const staticRoutes = [
    '',
    '/merge-pdf',
    '/split-pdf',
    '/compress-pdf',
    '/rotate-pdf',
    '/protect-pdf',
    '/images-to-pdf',
    '/how-it-works',
    '/privacy',
    '/terms',
  ];

  const pairs = await getSupportedPairsForBuild();
  const convertRoutes = pairs.map((p) => `/convert/${p.pair}`);
  const toolRoutes = TOOLS_CATALOG.map((t) => t.href);

  const uniqueRoutes = Array.from(new Set([...staticRoutes, ...toolRoutes, ...convertRoutes]));

  return uniqueRoutes.map((route) => ({
    url: `${baseUrl}${route}`,
    lastModified: now,
    changeFrequency: route === '' ? 'weekly' : 'monthly',
    priority: route === '' ? 1.0 : 0.8,
  }));
}
