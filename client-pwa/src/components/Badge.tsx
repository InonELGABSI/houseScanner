import { ReactNode } from 'react';

type BadgeVariant = 'success' | 'warning' | 'danger' | 'info' | 'default';

interface BadgeProps {
  variant?: BadgeVariant;
  children: ReactNode;
  className?: string;
}

const variantStyles: Record<BadgeVariant, string> = {
  success: 'bg-green-900/30 text-green-400 border-green-700/30',
  warning: 'bg-yellow-900/30 text-yellow-400 border-yellow-700/30',
  danger: 'bg-red-900/30 text-red-400 border-red-700/30',
  info: 'bg-blue-900/30 text-blue-400 border-blue-700/30',
  default: 'bg-slate-700/50 text-slate-300 border-slate-600/30',
};

export function Badge({ variant = 'default', children, className = '' }: BadgeProps) {
  return (
    <span
      className={`
        inline-flex items-center px-2 py-1 rounded-full text-xs font-medium border
        ${variantStyles[variant]}
        ${className}
      `}
    >
      {children}
    </span>
  );
}
