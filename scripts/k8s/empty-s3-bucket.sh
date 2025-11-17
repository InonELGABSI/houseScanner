#!/bin/bash

# =============================================================================
# Empty S3 Bucket - Uses Python boto3 (fastest and most reliable)
# =============================================================================

BUCKET="${1}"

if [ -z "$BUCKET" ]; then
    echo "Usage: $0 <bucket-name>"
    exit 1
fi

echo "🧹 Deleting S3 bucket: $BUCKET (including all versions)"

# Check if bucket exists
if ! aws s3api head-bucket --bucket "$BUCKET" 2>/dev/null; then
    echo "✅ Bucket does not exist - skipping"
    exit 0
fi

# Use Python boto3 to delete all versions and the bucket
echo "📦 Using Python boto3 for fast deletion..."
python3 -c "
import boto3
import sys

bucket = '$BUCKET'
s3 = boto3.resource('s3')
bucket_obj = s3.Bucket(bucket)

try:
    print(f'Deleting all objects and versions from {bucket}...')
    bucket_obj.object_versions.delete()
    print('✅ All objects and versions deleted!')
    bucket_obj.delete()
    print('✅ Bucket deleted!')
except Exception as e:
    print(f'⚠️  Error: {e}')
    sys.exit(1)
" || {
    echo "⚠️  Python deletion failed, trying AWS CLI fallback..."
    aws s3 rm s3://$BUCKET --recursive --quiet || true
    aws s3 rb s3://$BUCKET --force || true
}

echo "✅ Done!"

# Step 3: Delete all delete markers
echo ""
echo "🗑️  Step 3: Deleting all delete markers..."
MARKERS=$(aws s3api list-object-versions --bucket $BUCKET --query 'DeleteMarkers[].{Key:Key,VersionId:VersionId}' --output json 2>/dev/null || echo "[]")

if [ "$MARKERS" != "[]" ] && [ "$MARKERS" != "null" ]; then
    MARKER_COUNT=$(echo "$MARKERS" | jq '. | length')
    echo "  Found $MARKER_COUNT delete markers to remove"
    
    echo "$MARKERS" | jq -c '.[]' | while read -r obj; do
        KEY=$(echo "$obj" | jq -r '.Key')
        VER=$(echo "$obj" | jq -r '.VersionId')
        aws s3api delete-object --bucket "$BUCKET" --key "$KEY" --version-id "$VER" >/dev/null 2>&1 || true
    done
    echo "  ✅ Deleted all markers"
else
    echo "  No delete markers found"
fi

# Step 4: Verify bucket is empty
echo ""
echo "✅ Step 4: Verifying bucket is empty..."
REMAINING_VERSIONS=$(aws s3api list-object-versions --bucket $BUCKET --query 'Versions' --output json 2>/dev/null | jq '. // [] | length')
REMAINING_MARKERS=$(aws s3api list-object-versions --bucket $BUCKET --query 'DeleteMarkers' --output json 2>/dev/null | jq '. // [] | length')

if [ "$REMAINING_VERSIONS" = "0" ] && [ "$REMAINING_MARKERS" = "0" ]; then
    echo "✅ Bucket is completely empty and ready for deletion!"
else
    echo "⚠️  Warning: Bucket still has $REMAINING_VERSIONS versions and $REMAINING_MARKERS markers"
    exit 1
fi

echo ""
echo "✅ Done! Bucket $BUCKET is empty."

echo ""
echo "Done!"
