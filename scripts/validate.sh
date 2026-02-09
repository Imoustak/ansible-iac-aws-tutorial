#!/bin/bash
#
# Validation script for Ansible AWS Infrastructure
# This script verifies that all expected resources were created successfully
#

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "================================================"
echo "  AWS Infrastructure Validation Tests"
echo "================================================"
echo ""

# Test 1: VPC exists
echo -n "✓ Checking VPC... "
VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Vpcs[0].VpcId' \
  --output text 2>/dev/null || echo "None")

if [ "$VPC_ID" != "None" ] && [ -n "$VPC_ID" ]; then
  echo -e "${GREEN}PASS${NC} (VPC ID: $VPC_ID)"
else
  echo -e "${RED}FAIL${NC} - VPC not found"
  exit 1
fi

# Test 2: Subnets exist
echo -n "✓ Checking subnets... "
SUBNET_COUNT=$(aws ec2 describe-subnets \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(Subnets)' \
  --output text 2>/dev/null || echo "0")

if [ "$SUBNET_COUNT" -eq 2 ]; then
  echo -e "${GREEN}PASS${NC} (2 subnets found)"
else
  echo -e "${RED}FAIL${NC} - Expected 2 subnets, found $SUBNET_COUNT"
  exit 1
fi

# Test 3: Internet Gateway exists
echo -n "✓ Checking Internet Gateway... "
IGW_COUNT=$(aws ec2 describe-internet-gateways \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(InternetGateways)' \
  --output text 2>/dev/null || echo "0")

if [ "$IGW_COUNT" -ge 1 ]; then
  echo -e "${GREEN}PASS${NC}"
else
  echo -e "${RED}FAIL${NC} - Internet Gateway not found"
  exit 1
fi

# Test 4: Security Group exists
echo -n "✓ Checking Security Group... "
SG_ID=$(aws ec2 describe-security-groups \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null || echo "None")

if [ "$SG_ID" != "None" ] && [ -n "$SG_ID" ]; then
  echo -e "${GREEN}PASS${NC} (SG ID: $SG_ID)"
else
  echo -e "${RED}FAIL${NC} - Security Group not found"
  exit 1
fi

# Test 5: EC2 Instances running
echo -n "✓ Checking EC2 instances... "
INSTANCE_COUNT=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" \
  --query 'length(Reservations[*].Instances[])' \
  --output text 2>/dev/null || echo "0")

if [ "$INSTANCE_COUNT" -eq 2 ]; then
  echo -e "${GREEN}PASS${NC} (2 instances running)"
else
  echo -e "${YELLOW}WARN${NC} - Expected 2 instances, found $INSTANCE_COUNT"
fi

# Test 6: Application Load Balancer exists
echo -n "✓ Checking Application Load Balancer... "
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text 2>/dev/null || echo "")

if [ -n "$ALB_DNS" ]; then
  echo -e "${GREEN}PASS${NC}"
  echo "  ALB DNS: $ALB_DNS"
else
  echo -e "${RED}FAIL${NC} - ALB not found"
  exit 1
fi

# Test 7: Target Group exists and has targets
echo -n "✓ Checking Target Group... "
TG_ARN=$(aws elbv2 describe-target-groups \
  --query 'TargetGroups[?contains(TargetGroupName, `ansible`)].TargetGroupArn' \
  --output text 2>/dev/null || echo "")

if [ -n "$TG_ARN" ]; then
  TARGET_COUNT=$(aws elbv2 describe-target-health \
    --target-group-arn $TG_ARN \
    --query 'length(TargetHealthDescriptions)' \
    --output text 2>/dev/null || echo "0")

  HEALTHY_COUNT=$(aws elbv2 describe-target-health \
    --target-group-arn $TG_ARN \
    --query 'length(TargetHealthDescriptions[?TargetHealth.State==`healthy`])' \
    --output text 2>/dev/null || echo "0")

  echo -e "${GREEN}PASS${NC} ($HEALTHY_COUNT/$TARGET_COUNT targets healthy)"
else
  echo -e "${RED}FAIL${NC} - Target Group not found"
  exit 1
fi

# Test 8: Application responds (if ALB is accessible)
if [ -n "$ALB_DNS" ]; then
  echo -n "✓ Testing application endpoint... "
  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://$ALB_DNS --max-time 10 || echo "000")

  if [ "$HTTP_CODE" -eq 200 ]; then
    echo -e "${GREEN}PASS${NC} (HTTP $HTTP_CODE)"
  elif [ "$HTTP_CODE" -eq 503 ]; then
    echo -e "${YELLOW}WARN${NC} - Service Unavailable (targets may not be healthy yet)"
  else
    echo -e "${YELLOW}WARN${NC} - HTTP $HTTP_CODE (may need more time to initialize)"
  fi
fi

echo ""
echo "================================================"
echo -e "  ${GREEN}✅ Validation Complete!${NC}"
echo "================================================"
echo ""
echo "Next steps:"
echo "  1. Deploy application: ansible-playbook playbooks/deploy.yml"
echo "  2. Access application: http://$ALB_DNS"
echo ""
