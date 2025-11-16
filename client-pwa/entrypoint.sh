#!/bin/sh
set -e

# Runtime environment variable substitution for Vite/React apps
# This replaces the API URL in the built JavaScript files with runtime values

# Default values if not provided
VITE_API_BASE_URL=${VITE_API_BASE_URL:-"http://localhost:3000/api/v1"}
VITE_WS_URL=${VITE_WS_URL:-"http://localhost:3000"}

echo "Configuring client-pwa with runtime environment variables..."
echo "VITE_API_BASE_URL: $VITE_API_BASE_URL"
echo "VITE_WS_URL: $VITE_WS_URL"

# Find and replace in all JavaScript files
# This replaces the build-time URLs with runtime URLs
find /usr/share/nginx/html -type f -name '*.js' -exec sed -i \
  -e "s|http://localhost:3000/api/v1|${VITE_API_BASE_URL}|g" \
  -e "s|http://localhost:3000|${VITE_WS_URL}|g" \
  -e "s|http://api\.housescanner\.prod\.local/api/v1|${VITE_API_BASE_URL}|g" \
  -e "s|http://api\.housescanner\.prod\.local|${VITE_WS_URL}|g" \
  {} \;

echo "Configuration complete. Starting nginx..."

# Start nginx
exec nginx -g 'daemon off;'
