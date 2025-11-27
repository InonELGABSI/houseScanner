import { ReactNode } from 'react';
import { ClipboardDocumentListIcon } from './icons';
import { Button } from './Button';

interface EmptyStateProps {
  icon?: React.ComponentType<{ className?: string }> | string;
  title: string;
  description?: string;
  action?: {
    label: string;
    onClick: () => void;
  };
  children?: ReactNode;
}

export function EmptyState({ icon, title, description, action, children }: EmptyStateProps) {
  const IconComponent = icon || ClipboardDocumentListIcon;
  
  return (
    <div className="flex flex-col items-center justify-center py-12 text-center">
      <div className="w-20 h-20 rounded-full bg-slate-800/50 backdrop-blur-sm border border-slate-700/50 flex items-center justify-center mb-4">
        {typeof IconComponent === 'string' ? (
          <span className="text-3xl">{IconComponent}</span>
        ) : (
          <IconComponent className="w-10 h-10 text-slate-400" />
        )}
      </div>
      <h3 className="text-lg font-semibold text-slate-300 mb-2">{title}</h3>
      {description && (
        <p className="text-slate-400 text-sm mb-6 max-w-sm">{description}</p>
      )}
      {action && (
        <Button onClick={action.onClick}>{action.label}</Button>
      )}
      {children}
    </div>
  );
}
