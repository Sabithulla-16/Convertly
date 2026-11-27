import { render, screen } from '@testing-library/react';
import { describe, expect, it, vi } from 'vitest';
import NotFoundPage from '@/app/not-found';
import { SiteFooter } from '@/components/site-footer';
import { SiteHeader } from '@/components/site-header';

vi.mock('next-themes', () => ({
  useTheme: () => ({
    theme: 'system',
    resolvedTheme: 'light',
    setTheme: vi.fn(),
  }),
}));

describe('Phase 1 Layout & Chrome', () => {
  it('renders SiteHeader with brand name and theme toggle', () => {
    render(<SiteHeader />);
    expect(screen.getByText('Convertly')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Change color theme' })).toBeInTheDocument();
  });

  it('renders SiteFooter with 24-hour deletion notice and legal links', () => {
    render(<SiteFooter />);
    expect(screen.getByText(/deleted after 24 hours/i)).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Privacy' })).toHaveAttribute('href', '/privacy');
    expect(screen.getByRole('link', { name: 'Terms' })).toHaveAttribute('href', '/terms');
  });

  it('renders NotFoundPage with recovery link', () => {
    render(<NotFoundPage />);
    expect(screen.getByRole('heading', { name: 'Page not found' })).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Go to converter' })).toHaveAttribute('href', '/');
  });
});
