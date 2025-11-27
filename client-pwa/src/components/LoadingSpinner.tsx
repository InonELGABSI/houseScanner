interface LoadingSpinnerProps {
  size?: 'sm' | 'md' | 'lg';
  message?: string;
}

const sizeStyles = {
  sm: 'w-6 h-6',
  md: 'w-12 h-12',
  lg: 'w-16 h-16',
};

export function LoadingSpinner({ size = 'md', message }: LoadingSpinnerProps) {
  return (
    <div className="min-h-full flex items-center justify-center">
      <div className="text-center">
        <div
          className={`${sizeStyles[size]} border-4 border-emerald-500 border-t-transparent rounded-full animate-spin mb-4 mx-auto`}
        />
        {message && <p className="text-slate-300">{message}</p>}
      </div>
    </div>
  );
}
