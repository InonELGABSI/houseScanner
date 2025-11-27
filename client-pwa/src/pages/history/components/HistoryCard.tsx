import { Badge } from '../../../components';
import { HomeIcon, ArrowRightIcon } from '../../../components/icons';

interface HistoryCardProps {
  id: string;
  address?: string;
  date: string;
  status: string;
  totalRooms: number;
  totalProducts: number;
  thumbnail?: string;
  onScanClick: (id: string) => void;
  onDelete: (id: string, event: React.MouseEvent) => void;
  isDeleting: boolean;
}

export function HistoryCard({
  id,
  address,
  date,
  status,
  totalRooms,
  totalProducts,
  thumbnail,
  onScanClick,
  onDelete,
  isDeleting,
}: HistoryCardProps) {
  const formatDate = (dateString: string) => {
    const d = new Date(dateString);
    return d.toLocaleDateString('en-US', {
      month: 'short',
      day: 'numeric',
      year: 'numeric',
    });
  };

  const getStatusBadge = () => {
    if (status === 'completed') {
      return <Badge variant="success">✓ Complete</Badge>;
    }
    if (status === 'processing') {
      return <Badge variant="warning">⏳ Processing</Badge>;
    }
    return <Badge variant="danger">⚠️ Failed</Badge>;
  };

  return (
    <div className="bg-slate-800/50 backdrop-blur-sm border border-slate-700/50 rounded-lg p-4 hover:bg-slate-700/50 transition-all group">
      <div className="flex items-center space-x-4">
        {/* Thumbnail */}
        <div
          onClick={() => onScanClick(id)}
          className="w-12 h-12 rounded-full bg-gradient-to-br from-emerald-500 to-emerald-700 shadow-lg flex items-center justify-center flex-shrink-0 cursor-pointer"
        >
          {thumbnail ? (
            <img
              src={thumbnail}
              alt="Scan thumbnail"
              className="w-full h-full rounded-full object-cover"
            />
          ) : (
            <HomeIcon className="w-6 h-6 text-emerald-100" />
          )}
        </div>

        {/* Content */}
        <div onClick={() => onScanClick(id)} className="flex-1 min-w-0 cursor-pointer">
          <div className="flex items-center justify-between mb-1">
            <h3 className="text-slate-200 font-medium truncate">
              {address || `Scan ${id.slice(0, 8)}`}
            </h3>
            <span className="text-xs text-slate-400 flex-shrink-0">{formatDate(date)}</span>
          </div>

          <div className="flex items-center justify-between">
            <div className="flex items-center space-x-4 text-sm text-slate-400">
              <span>{totalRooms} rooms</span>
              <span>{totalProducts} items</span>
            </div>

            <div className="flex items-center text-slate-400 group-hover:text-slate-300 transition-colors">
              <span className="text-sm mr-1">View</span>
              <ArrowRightIcon className="w-4 h-4" />
            </div>
          </div>

          {/* Status */}
          <div className="mt-2">{getStatusBadge()}</div>
        </div>

        {/* Delete Button */}
        <button
          onClick={(e) => onDelete(id, e)}
          disabled={isDeleting}
          className="p-2 text-slate-400 hover:text-red-400 hover:bg-red-500/10 rounded-lg transition-colors disabled:opacity-50 disabled:cursor-not-allowed flex-shrink-0"
          title="Delete scan"
        >
          {isDeleting ? (
            <div className="w-5 h-5 border-2 border-red-400 border-t-transparent rounded-full animate-spin"></div>
          ) : (
            <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
              <path
                strokeLinecap="round"
                strokeLinejoin="round"
                strokeWidth={2}
                d="M19 7l-.867 12.142A2 2 0 0116.138 21H7.862a2 2 0 01-1.995-1.858L5 7m5 4v6m4-6v6m1-10V4a1 1 0 00-1-1h-4a1 1 0 00-1 1v3M4 7h16"
              />
            </svg>
          )}
        </button>
      </div>
    </div>
  );
}
