import { ReactNode } from 'react';

interface PageHeaderProps {
  title: string;
  subtitle?: string;
  icon?: string;
  actions?: ReactNode;
  sticky?: boolean;
}

export function PageHeader({ title, subtitle, icon, actions, sticky = false }: PageHeaderProps) {
  const containerClasses = sticky
    ? 'sticky top-0 bg-slate-800/90 backdrop-blur-sm border-b border-slate-700/50 p-4 z-10'
    : 'text-center mb-6';

  return (
    <div className={containerClasses}>
      <div className={sticky ? 'flex items-center justify-between max-w-md mx-auto' : ''}>
        <div className={sticky ? 'text-center flex-1' : ''}>
          {icon && !sticky && (
            <span className="text-4xl mb-4 block">{icon}</span>
          )}
          <h1
            className={`font-bold bg-gradient-to-r from-emerald-400 to-emerald-600 bg-clip-text text-transparent ${
              sticky ? 'text-lg' : 'text-2xl'
            } mb-2`}
          >
            {title}
          </h1>
          {subtitle && <p className="text-slate-400">{subtitle}</p>}
        </div>
        {actions}
      </div>
    </div>
  );
}
