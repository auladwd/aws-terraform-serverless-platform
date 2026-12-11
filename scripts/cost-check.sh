#!/usr/bin/env bash
set -euo pipefail

REGION="${AWS_REGION:-ap-southeast-2}"

echo "=========================================="
echo " AWS Free Tier Resource & Leak Audit ($REGION)"
echo "=========================================="

echo ""
echo "1. Running / Stopped EC2 Instances:"
aws ec2 describe-instances \
  --region "$REGION" \
  --filters "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query "Reservations[].Instances[].[InstanceId,InstanceType,State.Name,PublicIpAddress,Tags[?Key=='Name']|[0].Value]" \
  --output table

echo ""
echo "2. Unattached / Active EBS Volumes (Free Tier limit: 30 GB total):"
aws ec2 describe-volumes \
  --region "$REGION" \
  --query "Volumes[].[VolumeId,Size,VolumeType,State]" \
  --output table

echo ""
echo "3. Allocated Elastic IPs (Unassociated EIPs cost ~$3.60/mo!):"
aws ec2 describe-addresses \
  --region "$REGION" \
  --query "Addresses[].[AllocationId,PublicIp,AssociationId]" \
  --output table

echo ""
echo "4. NAT Gateways (NOT Free Tier - should be empty!):"
aws ec2 describe-nat-gateways \
  --region "$REGION" \
  --filter "Name=state,Values=available,pending" \
  --query "NatGateways[].[NatGatewayId,State]" \
  --output table

echo ""
echo "Audit complete."
