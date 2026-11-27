import type { Config } from 'tailwindcss';

const config: Config = {
  darkMode: 'class',
  content: [
    './app/**/*.{ts,tsx}',
    './components/**/*.{ts,tsx}',
    './features/**/*.{ts,tsx}',
    './hooks/**/*.{ts,tsx}',
  ],
  theme: {
    extend: {
      fontFamily: {
        heading: ['var(--font-heading)', 'system-ui', 'sans-serif'],
        sans: ['var(--font-body)', 'system-ui', 'sans-serif'],
        mono: ['var(--font-mono)', 'ui-monospace', 'monospace'],
      },
      colors: {
        bg: 'var(--bg)',
        surface: 'var(--surface)',
        border: 'var(--border)',
        text: {
          DEFAULT: 'var(--text)',
          muted: 'var(--text-muted)',
        },
        primary: {
          DEFAULT: 'var(--primary)',
          hover: 'var(--primary-hover)',
          pressed: 'var(--primary-pressed)',
          tint: 'var(--primary-tint)',
          text: 'var(--primary-text)',
          foreground: 'var(--primary-foreground)',
        },
        status: {
          success: 'var(--status-success)',
          'success-tint': 'var(--status-success-tint)',
          warning: 'var(--status-warning)',
          'warning-tint': 'var(--status-warning-tint)',
          error: 'var(--status-error)',
          'error-tint': 'var(--status-error-tint)',
          info: 'var(--status-info)',
          'info-tint': 'var(--status-info-tint)',
        },
        category: {
          documents: 'var(--cat-documents)',
          'documents-tint': 'var(--cat-documents-tint)',
          spreadsheets: 'var(--cat-spreadsheets)',
          'spreadsheets-tint': 'var(--cat-spreadsheets-tint)',
          presentations: 'var(--cat-presentations)',
          'presentations-tint': 'var(--cat-presentations-tint)',
          pdf: 'var(--cat-pdf)',
          'pdf-tint': 'var(--cat-pdf-tint)',
          images: 'var(--cat-images)',
          'images-tint': 'var(--cat-images-tint)',
          text: 'var(--cat-text)',
          'text-tint': 'var(--cat-text-tint)',
        },
      },
      borderRadius: {
        card: 'var(--radius-card)',
        control: 'var(--radius-control)',
        pill: 'var(--radius-pill)',
      },
      spacing: {
        1: 'var(--space-1)',
        2: 'var(--space-2)',
        4: 'var(--space-3)',
        6: 'var(--space-4)',
        8: 'var(--space-5)',
        12: 'var(--space-6)',
        16: 'var(--space-7)',
      },
    },
  },
  plugins: [],
};

export default config;
