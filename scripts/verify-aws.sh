#!/usr/bin/env bash
set -euo pipefail

TF_DIR="${1:-terraform}"

echo "==> Checking AWS caller identity..."
aws sts get-caller-identity --output table

API_URL=$(terraform -chdir="$TF_DIR" output -raw api_gateway_url)
WEB_URL=$(terraform -chdir="$TF_DIR" output -raw web_dashboard_url)
WEB_HEALTH=$(terraform -chdir="$TF_DIR" output -raw web_health_url)
S3_BUCKET=$(terraform -chdir="$TF_DIR" output -raw s3_bucket_name)
DDB_TABLE=$(terraform -chdir="$TF_DIR" output -raw dynamodb_table_name)

echo ""
echo "==> 1. Verifying S3 artifact manifest in s3://$S3_BUCKET..."
aws s3 ls "s3://$S3_BUCKET/config/"

echo ""
echo "==> 2. Testing Serverless API (/health, /ping -> DynamoDB, /status)..."
curl -sf "$API_URL/health" && echo ""
curl -sf -X POST "$API_URL/ping" \
  -H "Content-Type: application/json" \
  -d '{"source":"verify-aws-script","message":"end-to-end verification"}' && echo ""
curl -sf "$API_URL/status" && echo ""

echo ""
echo "==> 3. Confirming DynamoDB item count in $DDB_TABLE..."
aws dynamodb scan --table-name "$DDB_TABLE" --select COUNT --output table

echo ""
echo "==> 4. Checking EC2 Nginx /health endpoint ($WEB_HEALTH)..."
echo "    (If EC2 just booted, cloud-init may take 45-90s to finish installing Nginx)"
for attempt in $(seq 1 12); do
  if curl -sf --max-time 5 "$WEB_HEALTH"; then
    echo ""
    echo "==> SUCCESS! Dashboard is live at: $WEB_URL"
    exit 0
  fi
  echo "    Attempt $attempt/12 waiting for Nginx..."
  sleep 10
done

echo "WARNING: EC2 Nginx health check timed out. Check EC2 cloud-init logs via SSM."
exit 1
