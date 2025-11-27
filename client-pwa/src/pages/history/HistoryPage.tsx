import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { scanAPI } from '../../api/scan';
import type { HistoryItem } from '../../types';
import { LoadingSpinner, ErrorState, EmptyState, PageHeader, Button } from '../../components';
import { HistoryCard } from './components';

export function HistoryPage() {
  const [history, setHistory] = useState<HistoryItem[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState<string>('');
  const [deletingId, setDeletingId] = useState<string | null>(null);
  const navigate = useNavigate();

  useEffect(() => {
    loadHistory();
  }, []);

  const loadHistory = async () => {
    try {
      setIsLoading(true);
      const data = await scanAPI.getScanHistory();
      // Transform the API response to match our HistoryItem interface
      const transformedData: HistoryItem[] = data.map(item => ({
        id: item.id,
        address: item.address,
        date: item.createdAt,
        status: item.status,
        totalRooms: 0, // Will be populated from detailed scan data
        totalProducts: 0, // Will be populated from detailed scan data
      }));
      setHistory(transformedData);
      setError('');
    } catch (err: any) {
      setError('Failed to load scan history');
      console.error('Error loading history:', err);
    } finally {
      setIsLoading(false);
    }
  };

  const handleScanClick = (scanId: string) => {
    navigate(`/summary/${scanId}`);
  };

  const handleDeleteScan = async (scanId: string, event: React.MouseEvent) => {
    event.stopPropagation(); // Prevent navigation when clicking delete
    
    if (!confirm('Are you sure you want to delete this scan? This action cannot be undone.')) {
      return;
    }

    try {
      setDeletingId(scanId);
      await scanAPI.deleteScan(scanId);
      
      // Remove from local state
      setHistory(prevHistory => prevHistory.filter(item => item.id !== scanId));
      
      console.log(`✅ Scan ${scanId} deleted successfully`);
    } catch (err: any) {
      console.error('❌ Error deleting scan:', err);
      alert('Failed to delete scan. Please try again.');
    } finally {
      setDeletingId(null);
    }
  };

  if (isLoading) {
    return <LoadingSpinner message="Loading history..." />;
  }

  if (error) {
    return <ErrorState message={error} onRetry={loadHistory} />;
  }

  return (
    <div className="min-h-full p-4 max-w-md mx-auto">
      <PageHeader title="Scan History" subtitle="View your previous house scans" />

      {history.length === 0 ? (
        <EmptyState
          icon="📋"
          title="No Scans Yet"
          description="Start your first house scan to see it here"
          action={{
            label: 'Start First Scan',
            onClick: () => navigate('/scan'),
          }}
        />
      ) : (
        <>
          <div className="space-y-4">
            {history.map((item) => (
              <HistoryCard
                key={item.id}
                id={item.id}
                address={item.address}
                date={item.date}
                status={item.status}
                totalRooms={item.totalRooms}
                totalProducts={item.totalProducts}
                thumbnail={item.thumbnail}
                onScanClick={handleScanClick}
                onDelete={handleDeleteScan}
                isDeleting={deletingId === item.id}
              />
            ))}
          </div>

          {/* Refresh Button */}
          <div className="mt-8 text-center">
            <Button onClick={loadHistory} variant="secondary" size="sm" icon={<span>🔄</span>}>
              Refresh
            </Button>
          </div>
        </>
      )}
    </div>
  );
}