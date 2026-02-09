#!/bin/bash
#
# Helper script to find the latest Amazon Linux 2023 AMI for a given region
#

REGION=${1:-us-east-1}

echo "================================================"
echo "  Finding Latest Amazon Linux 2023 AMI"
echo "================================================"
echo ""
echo "Region: $REGION"
echo ""

AMI_ID=$(aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-*" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text \
  --region $REGION 2>/dev/null)

if [ $? -eq 0 ] && [ -n "$AMI_ID" ] && [ "$AMI_ID" != "None" ]; then
  echo "✅ Found AMI: $AMI_ID"
  echo ""
  echo "Update your group_vars/all.yml with:"
  echo ""
  echo "  ami_id: $AMI_ID"
  echo ""
else
  echo "❌ Failed to find AMI for region: $REGION"
  echo ""
  echo "Please verify:"
  echo "  1. AWS credentials are configured"
  echo "  2. Region name is correct"
  echo "  3. You have permission to describe images"
  echo ""
  exit 1
fi
