import { Badge } from '../../../components';

interface RoomImage {
  id: string;
  url: string;
}

interface RoomCardProps {
  id: string;
  label: string;
  detectedRoomTypes: string[];
  images: RoomImage[];
  roomChecklist: {
    booleans_true?: string[];
    categoricals?: Record<string, string>;
  };
  roomProducts: {
    booleans_true?: string[];
    categoricals?: Record<string, string>;
  };
  formatItemName: (id: string, scope: 'rooms' | 'products') => string;
}

export function RoomCard({
  label,
  detectedRoomTypes,
  images,
  roomChecklist,
  roomProducts,
  formatItemName,
}: RoomCardProps) {
  const getCategoricalColor = (value: string) => {
    if (value === 'Good') return 'bg-green-500/20 text-green-400';
    if (value === 'Average') return 'bg-yellow-500/20 text-yellow-400';
    if (value === 'Poor') return 'bg-red-500/20 text-red-400';
    return 'bg-slate-600/30 text-slate-400';
  };

  return (
    <div className="bg-slate-800/50 rounded-xl p-5 border border-slate-700/50">
      {/* Room Header */}
      <div className="mb-4 pb-4 border-b border-slate-700/50">
        <div className="flex items-start justify-between mb-3">
          <div>
            <h3 className="text-xl font-bold text-slate-100">{label}</h3>
            {detectedRoomTypes.length > 0 && (
              <div className="flex flex-wrap gap-2 mt-2">
                {detectedRoomTypes.map((type) => (
                  <Badge key={type} variant="info" className="capitalize">
                    {type}
                  </Badge>
                ))}
              </div>
            )}
          </div>
          <Badge variant="default">
            {images.length} {images.length === 1 ? 'image' : 'images'}
          </Badge>
        </div>

        {/* Room Images */}
        {images.length > 0 && (
          <div className="flex gap-2 overflow-x-auto pb-2">
            {images.map((image) => (
              <img
                key={image.id}
                src={image.url}
                alt={label}
                className="w-20 h-20 rounded-lg object-cover flex-shrink-0 border-2 border-slate-600/30"
              />
            ))}
          </div>
        )}
      </div>

      {/* Room Issues Checklist */}
      {(roomChecklist.booleans_true?.length ||
        Object.keys(roomChecklist.categoricals || {}).length > 0) && (
        <div className="mb-4">
          <h4 className="text-sm font-bold text-slate-200 mb-3 uppercase tracking-wide">
            Room Issues & Conditions:
          </h4>

          {roomChecklist.booleans_true && roomChecklist.booleans_true.length > 0 && (
            <div className="mb-3">
              <p className="text-xs text-orange-400 mb-2 font-semibold">Issues Found:</p>
              <div className="space-y-2">
                {roomChecklist.booleans_true.map((item, idx) => (
                  <div
                    key={idx}
                    className="flex items-center gap-2 text-slate-300 bg-orange-500/10 px-3 py-2 rounded border border-orange-500/20"
                  >
                    <span className="text-orange-400">⚠️</span>
                    <span className="text-sm">{formatItemName(item, 'rooms')}</span>
                  </div>
                ))}
              </div>
            </div>
          )}

          {roomChecklist.categoricals && Object.keys(roomChecklist.categoricals).length > 0 && (
            <div>
              <p className="text-xs text-blue-400 mb-2 font-semibold">Condition Ratings:</p>
              <div className="grid grid-cols-1 gap-2">
                {Object.entries(roomChecklist.categoricals).map(([key, value]) => (
                  <div
                    key={key}
                    className="flex justify-between items-center bg-slate-700/30 px-3 py-2 rounded"
                  >
                    <span className="text-sm text-slate-300">{formatItemName(key, 'rooms')}:</span>
                    <span className={`text-sm font-semibold px-2 py-1 rounded ${getCategoricalColor(value)}`}>
                      {value}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}

      {/* Products Checklist */}
      {(roomProducts.booleans_true?.length ||
        Object.keys(roomProducts.categoricals || {}).length > 0) && (
        <div>
          <h4 className="text-sm font-bold text-slate-200 mb-3 uppercase tracking-wide">
            Products Detected:
          </h4>

          {roomProducts.booleans_true && roomProducts.booleans_true.length > 0 && (
            <div className="mb-3">
              <p className="text-xs text-emerald-400 mb-2 font-semibold">Items Found:</p>
              <div className="flex flex-wrap gap-2">
                {roomProducts.booleans_true.map((item, idx) => (
                  <Badge key={idx} variant="success">
                    {formatItemName(item, 'products')}
                  </Badge>
                ))}
              </div>
            </div>
          )}

          {roomProducts.categoricals && Object.keys(roomProducts.categoricals).length > 0 && (
            <div>
              <p className="text-xs text-blue-400 mb-2 font-semibold">Product Conditions:</p>
              <div className="grid grid-cols-1 gap-2">
                {Object.entries(roomProducts.categoricals).map(([key, value]) => (
                  <div
                    key={key}
                    className="flex justify-between items-center bg-slate-700/30 px-3 py-2 rounded"
                  >
                    <span className="text-sm text-slate-300">{formatItemName(key, 'products')}:</span>
                    <span className={`text-sm font-semibold px-2 py-1 rounded ${getCategoricalColor(value)}`}>
                      {value}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      )}
    </div>
  );
}
