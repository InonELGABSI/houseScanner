import { useEffect, useState } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { scanAPI } from '../../api/scan';
import type { ScanDetailsResponse } from '../../types';
import { LoadingSpinner, ErrorState, Button, ImageGallery, Card } from '../../components';
import { SummaryHeader, ChecklistSection, RoomCard } from './components';
import { ChevronLeftIcon, ClipboardDocumentListIcon } from '../../components/icons';

export function ScanSummaryPage() {
  const { scanId } = useParams<{ scanId: string }>();
  const navigate = useNavigate();
  const [scanDetails, setScanDetails] = useState<ScanDetailsResponse | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState<string>('');

  useEffect(() => {
    if (!scanId) {
      navigate('/history');
      return;
    }

    const loadScanDetails = async () => {
      try {
        setIsLoading(true);
        const data = await scanAPI.getScanDetails(scanId);
        setScanDetails(data);
        setError('');
      } catch (err: any) {
        setError('Failed to load scan details');
        console.error('❌ Error loading scan details:', err);
      } finally {
        setIsLoading(false);
      }
    };

    loadScanDetails();
  }, [scanId, navigate]);

  const handleBack = () => {
    navigate(-1);
  };

  // Extract computed data
  const totalRooms = scanDetails?.rooms.length ?? 0;
  const totalProducts = scanDetails?.summary?.summaryJson?.products
    ? Object.keys(scanDetails.summary.summaryJson.products).reduce((count, roomId) => {
        const roomProducts = scanDetails.summary?.summaryJson.products[roomId];
        return count + (roomProducts?.booleans_true?.length || 0);
      }, 0)
    : 0;
  const prosConsList = scanDetails?.summary?.prosConsJson || { pros: [], cons: [] };
  const houseTypes = scanDetails?.detectedHouseTypes || [];
  const houseData = scanDetails?.summary?.summaryJson?.house || { booleans_true: [], categoricals: {} };
  const roomsData = scanDetails?.summary?.summaryJson?.rooms || {};
  const productsData = scanDetails?.summary?.summaryJson?.products || {};
  const checklistMetadata = scanDetails?.summary?.summaryJson?.checklist_metadata || {
    house: {},
    rooms: {},
    products: {},
  };

  // Helper function to format item names with metadata lookup
  const formatItemName = (itemId: string, scope: 'house' | 'rooms' | 'products' = 'house') => {
    const metadata = checklistMetadata[scope]?.[itemId];
    if (metadata?.title) {
      return metadata.title;
    }
    return itemId.replace(/_/g, ' ').replace(/\b\w/g, (l) => l.toUpperCase());
  };

  if (isLoading) {
    return <LoadingSpinner message="Loading summary..." />;
  }

  if (error || !scanDetails) {
    return <ErrorState message={error || 'Scan not found'} onRetry={handleBack} retryLabel="Back" />;
  }

  return (
    <div className="min-h-full pb-4">
      {/* Header */}
      <div className="sticky top-0 bg-slate-800/90 backdrop-blur-sm border-b border-slate-700/50 p-4 z-10">
        <div className="flex items-center justify-between max-w-md mx-auto">
          <Button onClick={handleBack} variant="ghost" size="sm" className="flex items-center gap-1">
            <ChevronLeftIcon className="w-4 h-4" />
            Back
          </Button>
          <h1 className="text-lg font-semibold text-slate-200">Scan Summary</h1>
          <div className="w-16"></div>
        </div>
      </div>

      <div className="p-4 max-w-2xl mx-auto space-y-6">
        {/* Summary Header */}
        <SummaryHeader
          id={scanDetails.id}
          address={scanDetails.house.address ?? undefined}
          status={scanDetails.status}
          finishedAt={scanDetails.finishedAt ?? undefined}
          createdAt={scanDetails.createdAt}
          houseTypes={houseTypes}
          totalRooms={totalRooms}
          totalProducts={totalProducts}
          totalImages={scanDetails.images.length}
        />

        {/* House-Level Checklist */}
        <ChecklistSection
          title="House-Level Checklist"
          icon={ClipboardDocumentListIcon}
          booleanItems={houseData.booleans_true}
          categoricalItems={houseData.categoricals}
          formatItemName={(id) => formatItemName(id, 'house')}
        />

        {/* All Images Gallery */}
        {scanDetails.images && scanDetails.images.length > 0 && (
          <Card>
            <h2 className="text-2xl font-bold text-slate-200 flex items-center gap-2 mb-4">
              <span>📸</span>
              Complete Image Gallery ({scanDetails.images.length})
            </h2>
            <ImageGallery images={scanDetails.images} altPrefix="Scan image" />
          </Card>
        )}

        {/* Rooms Analysis */}
        {scanDetails.rooms && scanDetails.rooms.length > 0 && (
          <div className="space-y-4">
            <h2 className="text-2xl font-bold text-slate-200 flex items-center gap-2">
              <span>🚪</span>
              Rooms Analysis
            </h2>

            {scanDetails.rooms.map((room) => {
              const roomChecklist = roomsData[room.id] || { booleans_true: [], categoricals: {} };
              const roomProducts = productsData[room.id] || { booleans_true: [], categoricals: {} };

              return (
                <RoomCard
                  key={room.id}
                  id={room.id}
                  label={room.label}
                  detectedRoomTypes={room.detectedRoomTypes}
                  images={room.images}
                  roomChecklist={roomChecklist}
                  roomProducts={roomProducts}
                  formatItemName={formatItemName}
                />
              );
            })}
          </div>
        )}

        {/* Pros & Cons */}
        {(prosConsList.pros?.length > 0 || prosConsList.cons?.length > 0) && (
          <div className="space-y-4">
            <h2 className="text-2xl font-bold text-slate-200 flex items-center gap-2">
              <span>⚖️</span>
              Overall Assessment
            </h2>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {prosConsList.pros?.length > 0 && (
                <Card variant="gradient" className="from-emerald-900/20 to-emerald-800/10 border-emerald-500/30">
                  <h3 className="text-lg font-bold text-emerald-400 mb-4 flex items-center gap-2">
                    <span className="text-2xl">✓</span>
                    Strengths ({prosConsList.pros.length})
                  </h3>
                  <ul className="space-y-3">
                    {prosConsList.pros.map((pro: string, index: number) => (
                      <li key={index} className="flex items-start gap-3">
                        <span className="text-emerald-400 mt-1 flex-shrink-0">●</span>
                        <span className="text-sm text-slate-200 leading-relaxed">{pro}</span>
                      </li>
                    ))}
                  </ul>
                </Card>
              )}

              {prosConsList.cons?.length > 0 && (
                <Card variant="gradient" className="from-orange-900/20 to-orange-800/10 border-orange-500/30">
                  <h3 className="text-lg font-bold text-orange-400 mb-4 flex items-center gap-2">
                    <span className="text-2xl">⚠</span>
                    Areas for Improvement ({prosConsList.cons.length})
                  </h3>
                  <ul className="space-y-3">
                    {prosConsList.cons.map((con: string, index: number) => (
                      <li key={index} className="flex items-start gap-3">
                        <span className="text-orange-400 mt-1 flex-shrink-0">●</span>
                        <span className="text-sm text-slate-200 leading-relaxed">{con}</span>
                      </li>
                    ))}
                  </ul>
                </Card>
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
