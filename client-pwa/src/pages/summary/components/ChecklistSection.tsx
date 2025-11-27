import { ClipboardDocumentListIcon } from '../../../components/icons';

interface ChecklistSectionProps {
  title: string;
  icon?: React.ComponentType<{ className?: string }>;
  booleanItems?: string[];
  categoricalItems?: Record<string, string>;
  formatItemName: (id: string) => string;
}

export function ChecklistSection({
  title,
  icon,
  booleanItems = [],
  categoricalItems = {},
  formatItemName,
}: ChecklistSectionProps) {
  const IconComponent = icon || ClipboardDocumentListIcon;
  const hasBooleans = booleanItems.length > 0;
  const hasCategoricals = Object.keys(categoricalItems).length > 0;

  if (!hasBooleans && !hasCategoricals) {
    return null;
  }

  const getCategoricalColor = (value: string) => {
    if (value === 'Good') return 'bg-green-500/20 text-green-400';
    if (value === 'Average') return 'bg-yellow-500/20 text-yellow-400';
    if (value === 'Poor') return 'bg-red-500/20 text-red-400';
    return 'bg-slate-600/30 text-slate-400';
  };

  return (
    <div className="bg-slate-800/50 rounded-xl p-5 border border-slate-700/50">
      <h3 className="text-xl font-bold text-slate-200 mb-4 flex items-center gap-2">
        <IconComponent className="w-6 h-6 text-emerald-400" />
        {title}
      </h3>

      {/* Boolean Issues */}
      {hasBooleans && (
        <div className="mb-4">
          <h4 className="text-sm font-semibold text-orange-400 mb-2 uppercase tracking-wide">
            Issues Detected:
          </h4>
          <div className="space-y-2">
            {booleanItems.map((item, idx) => (
              <div
                key={idx}
                className="flex items-center gap-2 text-slate-300 bg-orange-500/10 px-3 py-2 rounded border border-orange-500/20"
              >
                <span className="text-orange-400">⚠️</span>
                <span className="text-sm">{formatItemName(item)}</span>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Categorical Assessments */}
      {hasCategoricals && (
        <div>
          <h4 className="text-sm font-semibold text-blue-400 mb-2 uppercase tracking-wide">
            Assessments:
          </h4>
          <div className="grid grid-cols-1 gap-2">
            {Object.entries(categoricalItems).map(([key, value]) => (
              <div
                key={key}
                className="flex justify-between items-center bg-slate-700/30 px-3 py-2 rounded"
              >
                <span className="text-sm text-slate-300">{formatItemName(key)}:</span>
                <span className={`text-sm font-semibold px-2 py-1 rounded ${getCategoricalColor(value)}`}>
                  {value}
                </span>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
