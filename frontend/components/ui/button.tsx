import { forwardRef, type ButtonHTMLAttributes } from 'react';
import { Slot } from '@radix-ui/react-slot';
import { cn } from '@/lib/utils';

export type ButtonVariant = 'primary' | 'secondary' | 'outline' | 'ghost';
export type ButtonSize = 'default' | 'sm' | 'icon';

export interface ButtonProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  variant?: ButtonVariant;
  size?: ButtonSize;
  asChild?: boolean;
}

const VARIANT_CLASSES: Record<ButtonVariant, string> = {
  primary:
    'bg-primary text-primary-foreground hover:bg-primary-hover active:bg-primary-pressed border border-transparent',
  secondary:
    'bg-surface text-text border border-border hover:bg-primary-tint hover:text-primary-text',
  outline:
    'bg-transparent text-text border border-border hover:bg-surface',
  ghost:
    'bg-transparent text-text-muted border border-transparent hover:bg-surface hover:text-text',
};

const SIZE_CLASSES: Record<ButtonSize, string> = {
  default: 'min-h-[44px] px-4 py-2 text-sm font-medium',
  sm: 'min-h-[44px] sm:min-h-[36px] px-3 py-1.5 text-sm font-medium',
  icon: 'h-11 w-11 p-0',
};

export const Button = forwardRef<HTMLButtonElement, ButtonProps>(
  ({ className, variant = 'primary', size = 'default', asChild = false, ...props }, ref) => {
    const Comp = asChild ? Slot : 'button';
    return (
      <Comp
        ref={ref}
        className={cn(
          'inline-flex items-center justify-center gap-2 rounded-control transition-colors duration-150 disabled:pointer-events-none disabled:opacity-50',
          VARIANT_CLASSES[variant],
          SIZE_CLASSES[size],
          className,
        )}
        {...props}
      />
    );
  },
);

Button.displayName = 'Button';
