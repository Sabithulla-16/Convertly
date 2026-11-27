'use client';

import * as DropdownMenu from '@radix-ui/react-dropdown-menu';
import { Check, Monitor, Moon, Sun } from 'lucide-react';
import { useTheme } from 'next-themes';
import { Button } from '@/components/ui/button';
import { useMounted } from '@/hooks/use-mounted';

const THEME_OPTIONS = [
  { value: 'light', label: 'Light', icon: Sun },
  { value: 'dark', label: 'Dark', icon: Moon },
  { value: 'system', label: 'System', icon: Monitor },
] as const;

export function ThemeToggle() {
  const { theme, resolvedTheme, setTheme } = useTheme();
  const mounted = useMounted();

  const ActiveIcon = !mounted
    ? Monitor
    : resolvedTheme === 'dark'
      ? Moon
      : Sun;

  return (
    <DropdownMenu.Root>
      <DropdownMenu.Trigger asChild>
        <Button
          variant="outline"
          size="icon"
          aria-label="Change color theme"
          title="Change color theme"
        >
          <ActiveIcon className="h-4 w-4" strokeWidth={1.75} aria-hidden="true" />
        </Button>
      </DropdownMenu.Trigger>

      <DropdownMenu.Portal>
        <DropdownMenu.Content
          align="end"
          sideOffset={8}
          className="z-50 min-w-[152px] rounded-card border border-border bg-bg p-1 shadow-md"
        >
          {THEME_OPTIONS.map(({ value, label, icon: Icon }) => {
            const isSelected = mounted && theme === value;
            return (
              <DropdownMenu.Item
                key={value}
                onSelect={() => setTheme(value)}
                className="flex min-h-[44px] cursor-pointer items-center justify-between rounded-control px-3 py-2 text-sm text-text outline-none transition-colors hover:bg-surface focus:bg-surface"
              >
                <span className="flex items-center gap-2">
                  <Icon className="h-4 w-4 text-text-muted" strokeWidth={1.75} aria-hidden="true" />
                  {label}
                </span>
                {isSelected && (
                  <Check className="h-4 w-4 text-primary-text" strokeWidth={1.75} aria-hidden="true" />
                )}
              </DropdownMenu.Item>
            );
          })}
        </DropdownMenu.Content>
      </DropdownMenu.Portal>
    </DropdownMenu.Root>
  );
}
