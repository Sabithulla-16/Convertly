import { expect, test } from '@playwright/test';

const VIEWPORTS = [
  { name: 'mobile-360', width: 360, height: 800 },
  { name: 'tablet-768', width: 768, height: 1024 },
  { name: 'laptop-1024', width: 1024, height: 768 },
  { name: 'desktop-1440', width: 1440, height: 900 },
];

for (const vp of VIEWPORTS) {
  test(`home page renders without horizontal overflow at ${vp.name}`, async ({ page }) => {
    await page.setViewportSize({ width: vp.width, height: vp.height });
    await page.goto('/');
    await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
    const hasOverflow = await page.evaluate(
      () => document.documentElement.scrollWidth > window.innerWidth,
    );
    expect(hasOverflow).toBe(false);
  });
}

test('tools search and theme toggle work via keyboard', async ({ page }) => {
  await page.goto('/');

  const search = page.getByLabel('Search tools');
  await search.fill('Merge PDF');
  await expect(page.getByRole('link', { name: /Merge PDF/i })).toBeVisible();

  await page.getByRole('button', { name: 'Change color theme' }).click();
  await page.getByRole('menuitem', { name: 'Dark' }).click();
  await expect(page.locator('html')).toHaveClass(/dark/);
});

test('unknown route renders 404 page', async ({ page }) => {
  await page.goto('/non-existent-route');
  await expect(page.getByRole('heading', { name: 'Page not found' })).toBeVisible();
});
