import { Badge } from '../../../components';
import { HomeIcon, CalendarIcon } from '../../../components/icons';

interface SummaryHeaderProps {
  id: string;
  address?: string;
  status: string;
  finishedAt?: string;
  createdAt: string;
  houseTypes: string[];
  totalRooms: number;
  totalProducts: number;
  totalImages: number;
}

export function SummaryHeader({
  id,
  address,
  status,
  finishedAt,
  createdAt,
  houseTypes,
  totalRooms,
  totalProducts,
  totalImages,
}: SummaryHeaderProps) {
  const formatDate = (dateString: string) => {
    return new Date(dateString).toLocaleDateString('en-US', {
      weekday: 'long',
      year: 'numeric',
      month: 'long',
      day: 'numeric',
    });
  };

  const getStatusBadge = () => {
    if (status === 'succeeded') {
      return <Badge variant="success">{status.toUpperCase()}</Badge>;
    }
    if (status === 'running') {
      return <Badge variant="warning">{status.toUpperCase()}</Badge>;
    }
    return <Badge variant="danger">{status.toUpperCase()}</Badge>;
  };

  return (
    <div className="bg-gradient-to-br from-slate-800/70 to-slate-900/70 rounded-xl p-6 border border-emerald-500/30 shadow-lg">
      <div className="flex items-start justify-between mb-6">
        <div className="flex-1">
          <div className="flex items-center gap-2 mb-2">
            <HomeIcon className="w-8 h-8 text-emerald-400" />
            <h2 className="text-2xl font-bold text-slate-100">
              {address || `Scan ${id.slice(0, 8)}`}
            </h2>
          </div>
          {houseTypes.length > 0 && (
            <div className="flex flex-wrap gap-2 mt-2">
              {houseTypes.map((type) => (
                <span
                  key={type}
                  className="px-3 py-1 bg-emerald-500/20 text-emerald-400 rounded-full text-sm font-medium capitalize"
                >
                  {type}
                </span>
              ))}
            </div>
          )}
        </div>
        {getStatusBadge()}
      </div>

      <div className="flex items-center gap-2 text-sm text-slate-400 mb-6">
        <CalendarIcon className="w-4 h-4" />
        <span>{formatDate(finishedAt || createdAt)}</span>
      </div>

      <div className="grid grid-cols-3 gap-4">
        <div className="text-center p-4 bg-slate-700/40 rounded-lg border border-slate-600/30">
          <div className="text-3xl font-bold text-emerald-400">{totalRooms}</div>
          <div className="text-xs uppercase tracking-wide text-slate-400 mt-1">Rooms</div>
        </div>
        <div className="text-center p-4 bg-slate-700/40 rounded-lg border border-slate-600/30">
          <div className="text-3xl font-bold text-emerald-400">{totalProducts}</div>
          <div className="text-xs uppercase tracking-wide text-slate-400 mt-1">Products</div>
        </div>
        <div className="text-center p-4 bg-slate-700/40 rounded-lg border border-slate-600/30">
          <div className="text-3xl font-bold text-emerald-400">{totalImages}</div>
          <div className="text-xs uppercase tracking-wide text-slate-400 mt-1">Images</div>
        </div>
      </div>
    </div>
  );
}
