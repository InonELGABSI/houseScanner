import { HTMLAttributes, ReactNode } from 'react';

interface CardProps extends HTMLAttributes<HTMLDivElement> {
  variant?: 'default' | 'gradient' | 'ghost';
  children: ReactNode;
}

const variantStyles = {
  default: 'bg-slate-800/50 backdrop-blur-sm border border-slate-700/50',
  gradient: 'bg-gradient-to-br from-slate-800/70 to-slate-900/70 border border-emerald-500/30 shadow-lg',
  ghost: 'bg-slate-900/40 border border-slate-700/60',
};

export function Card({ variant = 'default', children, className = '', ...props }: CardProps) {
  return (
    <div
      className={`${variantStyles[variant]} rounded-xl p-5 ${className}`}
      {...props}
    >
      {children}
    </div>
  );
}
