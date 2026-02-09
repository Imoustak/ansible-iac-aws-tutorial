#!/bin/bash
#
# Cleanup verification script
# Checks if all AWS resources have been successfully deleted
#

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "================================================"
echo "  Checking for Remaining AWS Resources"
echo "================================================"
echo ""

ISSUES_FOUND=0

# Check VPCs
echo -n "Checking VPCs... "
VPC_COUNT=$(aws ec2 describe-vpcs \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(Vpcs)' \
  --output text 2>/dev/null || echo "0")

if [ "$VPC_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $VPC_COUNT VPC(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
  aws ec2 describe-vpcs \
    --filters "Name=tag:ManagedBy,Values=ansible" \
    --query 'Vpcs[*].[VpcId,Tags[?Key==`Name`].Value|[0]]' \
    --output table
fi

# Check Subnets
echo -n "Checking Subnets... "
SUBNET_COUNT=$(aws ec2 describe-subnets \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(Subnets)' \
  --output text 2>/dev/null || echo "0")

if [ "$SUBNET_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $SUBNET_COUNT subnet(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

# Check Internet Gateways
echo -n "Checking Internet Gateways... "
IGW_COUNT=$(aws ec2 describe-internet-gateways \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(InternetGateways)' \
  --output text 2>/dev/null || echo "0")

if [ "$IGW_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $IGW_COUNT IGW(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

# Check Security Groups
echo -n "Checking Security Groups... "
SG_COUNT=$(aws ec2 describe-security-groups \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(SecurityGroups)' \
  --output text 2>/dev/null || echo "0")

if [ "$SG_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $SG_COUNT security group(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

# Check EC2 Instances
echo -n "Checking EC2 Instances... "
INSTANCE_COUNT=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
    "Name=instance-state-name,Values=running,stopped,stopping,pending" \
  --query 'length(Reservations[*].Instances[])' \
  --output text 2>/dev/null || echo "0")

if [ "$INSTANCE_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $INSTANCE_COUNT instance(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
  aws ec2 describe-instances \
    --filters "Name=tag:ManagedBy,Values=ansible" \
      "Name=instance-state-name,Values=running,stopped,stopping,pending" \
    --query 'Reservations[*].Instances[*].[InstanceId,State.Name,Tags[?Key==`Name`].Value|[0]]' \
    --output table
fi

# Check Load Balancers
echo -n "Checking Load Balancers... "
ALB_COUNT=$(aws elbv2 describe-load-balancers \
  --query 'length(LoadBalancers[?contains(LoadBalancerName, `ansible`)])' \
  --output text 2>/dev/null || echo "0")

if [ "$ALB_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $ALB_COUNT ALB(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

# Check Target Groups
echo -n "Checking Target Groups... "
TG_COUNT=$(aws elbv2 describe-target-groups \
  --query 'length(TargetGroups[?contains(TargetGroupName, `ansible`)])' \
  --output text 2>/dev/null || echo "0")

if [ "$TG_COUNT" -eq 0 ]; then
  echo -e "${GREEN}✓ Clean${NC}"
else
  echo -e "${RED}✗ Found $TG_COUNT target group(s)${NC}"
  ISSUES_FOUND=$((ISSUES_FOUND + 1))
fi

echo ""
echo "================================================"

if [ "$ISSUES_FOUND" -eq 0 ]; then
  echo -e "  ${GREEN}✅ Cleanup Complete!${NC}"
  echo "  All resources have been successfully deleted."
  echo "================================================"
  exit 0
else
  echo -e "  ${RED}⚠️  Resources Still Exist${NC}"
  echo "  Found $ISSUES_FOUND resource type(s) remaining."
  echo "================================================"
  echo ""
  echo "To manually clean up remaining resources:"
  echo "  1. Re-run: ansible-playbook playbooks/teardown.yml"
  echo "  2. Check AWS Console for any orphaned resources"
  echo "  3. Manually delete resources if needed"
  echo ""
  exit 1
fi
