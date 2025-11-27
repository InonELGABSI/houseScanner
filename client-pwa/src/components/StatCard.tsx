interface StatCardProps {
  value: number | string;
  label: string;
  icon?: string;
}

export function StatCard({ value, label, icon }: StatCardProps) {
  return (
    <div className="text-center p-4 bg-slate-700/40 rounded-lg border border-slate-600/30">
      <div className="text-3xl font-bold text-emerald-400 flex items-center justify-center gap-2">
        {icon && <span className="text-2xl">{icon}</span>}
        {value}
      </div>
      <div className="text-xs uppercase tracking-wide text-slate-400 mt-1">{label}</div>
    </div>
  );
}
