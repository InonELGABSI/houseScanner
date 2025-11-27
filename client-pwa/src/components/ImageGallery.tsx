import { useState } from 'react';
import { ChevronLeftIcon, ChevronRightIcon } from './icons';

interface Image {
  id: string;
  url: string;
}

interface ImageGalleryProps {
  images: Image[];
  altPrefix?: string;
}

export function ImageGallery({ images, altPrefix = 'Image' }: ImageGalleryProps) {
  const [currentIndex, setCurrentIndex] = useState(0);

  if (images.length === 0) {
    return null;
  }

  const handlePrevious = () => {
    setCurrentIndex((prev) => (prev > 0 ? prev - 1 : images.length - 1));
  };

  const handleNext = () => {
    setCurrentIndex((prev) => (prev < images.length - 1 ? prev + 1 : 0));
  };

  return (
    <div className="space-y-4">
      {/* Main Image Display */}
      <div className="relative">
        <img
          src={images[currentIndex].url}
          alt={`${altPrefix} ${currentIndex + 1}`}
          className="w-full h-64 md:h-96 object-contain bg-slate-900/50 rounded-lg"
        />

        {images.length > 1 && (
          <>
            <button
              onClick={handlePrevious}
              className="absolute left-3 top-1/2 transform -translate-y-1/2 bg-black/70 hover:bg-black/90 text-white rounded-full w-10 h-10 flex items-center justify-center transition-all shadow-lg"
              aria-label="Previous image"
            >
              <ChevronLeftIcon className="w-5 h-5" />
            </button>
            <button
              onClick={handleNext}
              className="absolute right-3 top-1/2 transform -translate-y-1/2 bg-black/70 hover:bg-black/90 text-white rounded-full w-10 h-10 flex items-center justify-center transition-all shadow-lg"
              aria-label="Next image"
            >
              <ChevronRightIcon className="w-5 h-5" />
            </button>

            <div className="absolute bottom-3 left-1/2 transform -translate-x-1/2 bg-black/70 text-white px-4 py-2 rounded-full text-sm font-medium">
              {currentIndex + 1} / {images.length}
            </div>
          </>
        )}
      </div>

      {/* Thumbnail Grid */}
      {images.length > 1 && (
        <div className="grid grid-cols-4 sm:grid-cols-6 md:grid-cols-8 gap-2">
          {images.map((image, index) => (
            <button
              key={image.id}
              onClick={() => setCurrentIndex(index)}
              className={`aspect-square rounded-lg overflow-hidden border-2 transition-all hover:scale-105 ${
                index === currentIndex
                  ? 'border-emerald-500 ring-2 ring-emerald-500/50 scale-105'
                  : 'border-slate-600/50 opacity-70 hover:opacity-100'
              }`}
            >
              <img
                src={image.url}
                alt={`Thumbnail ${index + 1}`}
                className="w-full h-full object-cover"
              />
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
