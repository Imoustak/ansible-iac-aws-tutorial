# Testing Guide

This guide helps you test the Ansible AWS infrastructure tutorial thoroughly with the new **private subnet architecture**.

## Table of Contents

- [Pre-flight Checks](#pre-flight-checks)
- [Testing Workflow](#testing-workflow)
- [Validation Tests](#validation-tests)
- [Integration Tests](#integration-tests)
- [Cleanup Verification](#cleanup-verification)
- [Automated Testing](#automated-testing)

## Pre-flight Checks

### 1. Environment Verification

```bash
# Check Python version
python3 --version
# Expected: Python 3.8 or higher

# Check Ansible version
ansible --version
# Expected: ansible [core 2.14.0] or higher

# Check AWS CLI
aws --version
# Expected: aws-cli/2.x or higher

# Check SSM plugin (NEW - REQUIRED)
session-manager-plugin --version
# Expected: 1.x or higher

# Verify AWS credentials
aws sts get-caller-identity
# Should return your AWS account info
```

### 2. Configuration Validation

```bash
# Validate playbook syntax
ansible-playbook playbooks/provision.yml --syntax-check
ansible-playbook playbooks/deploy.yml --syntax-check
ansible-playbook playbooks/teardown.yml --syntax-check

# Check for required variables
grep -E "key_name|ami_id|enable_nat_gateway" group_vars/all.yml

# Verify key pair exists
aws ec2 describe-key-pairs --key-names YOUR-KEY-NAME
```

### 3. Dependency Check

```bash
# Verify Python packages
pip list | grep -E "ansible|boto3|botocore"

# Verify Ansible collections
ansible-galaxy collection list | grep -E "amazon.aws|community.aws"

# Verify SSM plugin
which session-manager-plugin
```

## Testing Workflow

### Phase 1: Provision Infrastructure

```bash
# Run provision playbook
time ansible-playbook playbooks/provision.yml

# Expected duration: 6-8 minutes (NAT Gateway takes extra time)
# Expected result: All tasks successful, ALB DNS name displayed
```

**What to verify:**

#### 1. VPC Created
```bash
aws ec2 describe-vpcs \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Vpcs[*].[VpcId,CidrBlock,Tags[?Key==`Name`].Value|[0]]' \
  --output table

# Expected: 1 VPC with 10.0.0.0/16 CIDR
```

#### 2. Subnets Created (4 Total: 2 Public + 2 Private)
```bash
aws ec2 describe-subnets \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Subnets[*].[SubnetId,CidrBlock,AvailabilityZone,Tags[?Key==`Type`].Value|[0]]' \
  --output table

# Expected:
# - 2 public subnets (10.0.1.0/24, 10.0.2.0/24)
# - 2 private subnets (10.0.10.0/24, 10.0.11.0/24)
# - Different AZs (us-east-1a, us-east-1b)
```

#### 3. Internet Gateway Attached
```bash
aws ec2 describe-internet-gateways \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'InternetGateways[*].[InternetGatewayId,Attachments[0].VpcId]' \
  --output table

# Expected: 1 IGW attached to VPC
```

#### 4. NAT Gateway Created (NEW)
```bash
aws ec2 describe-nat-gateways \
  --filter "Name=tag:ManagedBy,Values=ansible" \
  --query 'NatGateways[*].[NatGatewayId,State,SubnetId,NatGatewayAddresses[0].PublicIp]' \
  --output table

# Expected: 1 NAT Gateway in "available" state in public subnet
```

#### 5. Elastic IP for NAT Gateway (NEW)
```bash
aws ec2 describe-addresses \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Addresses[*].[AllocationId,PublicIp,AssociationId]' \
  --output table

# Expected: 1 EIP allocated and associated with NAT Gateway
```

#### 6. Route Tables (2 Total: Public + Private)
```bash
aws ec2 describe-route-tables \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'RouteTables[*].{ID:RouteTableId,Name:Tags[?Key==`Name`].Value|[0],Routes:Routes[*].{Dest:DestinationCidrBlock,Target:GatewayId||NatGatewayId}}' \
  --output json

# Expected:
# - Public RT: Routes to IGW (0.0.0.0/0 → igw-xxx)
# - Private RT: Routes to NAT Gateway (0.0.0.0/0 → nat-xxx)
```

#### 7. Security Groups (2 Total: ALB + EC2)
```bash
aws ec2 describe-security-groups \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'SecurityGroups[*].[GroupId,GroupName,Tags[?Key==`Purpose`].Value|[0]]' \
  --output table

# Expected:
# - ALB SG: ansible-tutorial-alb-sg
# - EC2 SG: ansible-tutorial-ec2-sg
```

**Verify ALB Security Group Rules:**
```bash
aws ec2 describe-security-groups \
  --filters "Name=tag:Purpose,Values=alb" "Name=tag:ManagedBy,Values=ansible" \
  --query 'SecurityGroups[0].IpPermissions' \
  --output json

# Expected: HTTP (80) and HTTPS (443) from 0.0.0.0/0
```

**Verify EC2 Security Group Rules:**
```bash
aws ec2 describe-security-groups \
  --filters "Name=tag:Purpose,Values=ec2" "Name=tag:ManagedBy,Values=ansible" \
  --query 'SecurityGroups[0].IpPermissions' \
  --output json

# Expected: HTTP (80) from ALB SG only, SSH (22) from VPC CIDR only
```

#### 8. EC2 Instances in Private Subnets (NO Public IPs)
```bash
aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" \
  --query 'Reservations[*].Instances[*].[InstanceId,PublicIpAddress,PrivateIpAddress,SubnetId,State.Name,Tags[?Key==`Tier`].Value|[0]]' \
  --output table

# CRITICAL: PublicIpAddress should be "None" for both instances
# PrivateIpAddress should be 10.0.10.x or 10.0.11.x
# Tier tag should be "private"
```

#### 9. Load Balancer in Public Subnets
```bash
aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].{Name:LoadBalancerName,DNS:DNSName,Scheme:Scheme,Subnets:AvailabilityZones[*].SubnetId,State:State.Code}' \
  --output json

# Expected:
# - Scheme: "internet-facing"
# - Subnets: Public subnet IDs
# - State: "active"
```

#### 10. Target Group Health
```bash
# Get target group ARN
TG_ARN=$(aws elbv2 describe-target-groups \
  --query 'TargetGroups[?contains(TargetGroupName, `ansible`)].TargetGroupArn' \
  --output text)

# Check target health
aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN \
  --query 'TargetHealthDescriptions[*].[Target.Id,TargetHealth.State,TargetHealth.Reason]' \
  --output table

# Expected: Both targets in "healthy" state
```

### Phase 2: Deploy Application

```bash
# Run deploy playbook
time ansible-playbook playbooks/deploy.yml

# Expected duration: 3-4 minutes
# Expected result: Nginx installed and running on both instances via SSM
```

**What to verify:**

#### 1. SSM Connectivity (Not SSH!)
```bash
# Get instance ID
INSTANCE_ID=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' \
  --output text)

# Connect via SSM (should work without SSH keys)
aws ssm start-session --target $INSTANCE_ID

# Expected: Session starts successfully
# Type "exit" to close session
```

#### 2. Instances Registered with SSM
```bash
aws ssm describe-instance-information \
  --filters "Key=tag:ManagedBy,Values=ansible" \
  --query 'InstanceInformationList[*].[InstanceId,PingStatus,PlatformName]' \
  --output table

# Expected: Both instances with PingStatus "Online"
```

#### 3. Nginx Running on Instances
```bash
# Connect to instance and check Nginx
INSTANCE_ID=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[0].Instances[0].InstanceId' \
  --output text)

aws ssm start-session --target $INSTANCE_ID

# In the SSM session:
sudo systemctl status nginx
curl -I http://localhost

# Expected: Nginx active and responding with 200 OK
# Type "exit" to close
```

#### 4. Load Balancer Response
```bash
# Get ALB DNS
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text)

# Test ALB connectivity
curl -I http://$ALB_DNS
# Expected: HTTP/1.1 200 OK

# Test application response
curl -s http://$ALB_DNS | grep "Hello from Ansible"
# Expected: Should find the text
```

#### 5. Load Balancing Verification
```bash
# Make multiple requests and extract hostname
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text)

for i in {1..10}; do
  curl -s http://$ALB_DNS | grep -oP 'Hostname: \K[^<]+'
  sleep 1
done

# Expected: Should see both instance hostnames alternating
```

### Phase 3: Security Testing

#### 1. Verify Instances Have NO Public IPs
```bash
aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[*].Instances[*].[InstanceId,PublicIpAddress]' \
  --output table

# CRITICAL: PublicIpAddress must be "None" for security
```

#### 2. Verify Cannot SSH Directly
```bash
# This should FAIL (and that's correct!)
INSTANCE_IP=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[0].Instances[0].PrivateIpAddress' \
  --output text)

ssh -i ~/.ssh/your-key.pem ec2-user@$INSTANCE_IP
# Expected: Connection timeout (instances have no public IPs)
```

#### 3. Verify NAT Gateway Outbound Access
```bash
# Connect to instance via SSM
INSTANCE_ID=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[0].Instances[0].InstanceId' \
  --output text)

aws ssm start-session --target $INSTANCE_ID

# In SSM session, test outbound connectivity:
ping -c 3 8.8.8.8
curl -I https://aws.amazon.com

# Expected: Both should work (via NAT Gateway)
# Type "exit" to close
```

#### 4. Verify Security Group Isolation
```bash
# Try to access instance HTTP port directly (should fail)
INSTANCE_IP=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[0].Instances[0].PrivateIpAddress' \
  --output text)

curl --connect-timeout 5 http://$INSTANCE_IP
# Expected: Connection timeout (no public IP, can't reach from internet)
```

### Phase 4: Functional Testing

#### 1. Browser Test
```bash
# Get ALB DNS
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text)

echo "Open in browser: http://$ALB_DNS"
```

- Open URL in browser
- Verify page loads with styling
- Refresh multiple times
- Confirm you see different hostnames (load balancing)

#### 2. Health Check Test
```bash
# Simulate instance failure by stopping Nginx on one instance
INSTANCE_ID=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'Reservations[0].Instances[0].InstanceId' \
  --output text)

# Connect and stop Nginx
aws ssm start-session --target $INSTANCE_ID
# In session: sudo systemctl stop nginx
# Type "exit"

# Wait for health check to fail (30-60 seconds)
sleep 60

# Get ALB DNS and test
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text)

# All traffic should go to healthy instance
for i in {1..5}; do
  curl -s http://$ALB_DNS | grep -oP 'Hostname: \K[^<]+'
done
# Expected: Only one hostname (unhealthy instance removed from rotation)

# Restart Nginx
aws ssm start-session --target $INSTANCE_ID
# In session: sudo systemctl start nginx
# Type "exit"
```

#### 3. Idempotency Test
```bash
# Run provision again - should make minimal changes
ansible-playbook playbooks/provision.yml

# Expected: Most tasks show "ok" (green), not "changed" (yellow)
# NAT Gateway and EIP should not be recreated

# Run deploy again - should make no changes
ansible-playbook playbooks/deploy.yml

# Expected: Most tasks show "ok" (green)
```

### Phase 5: Teardown

```bash
# Run teardown playbook
time ansible-playbook playbooks/teardown.yml

# Type 'yes' when prompted
# Expected duration: 5-6 minutes (NAT Gateway deletion takes time)
# Expected result: All resources deleted
```

## Validation Tests

### Automated Validation Script

Create `scripts/validate_architecture.sh`:

```bash
#!/bin/bash

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "=========================================="
echo "  Architecture Validation Tests"
echo "=========================================="
echo ""

# Test 1: Verify 4 subnets (2 public, 2 private)
echo -n "1. Checking subnets... "
SUBNET_COUNT=$(aws ec2 describe-subnets \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(Subnets)' \
  --output text)

if [ "$SUBNET_COUNT" -eq 4 ]; then
  echo -e "${GREEN}PASS${NC} (4 subnets found)"
else
  echo -e "${RED}FAIL${NC} - Expected 4 subnets, found $SUBNET_COUNT"
  exit 1
fi

# Test 2: Verify instances in private subnets (NO public IPs)
echo -n "2. Checking EC2 instances in private subnets... "
PUBLIC_IP_COUNT=$(aws ec2 describe-instances \
  --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" \
  --query 'length(Reservations[*].Instances[?PublicIpAddress!=`null`])' \
  --output text)

if [ "$PUBLIC_IP_COUNT" -eq 0 ]; then
  echo -e "${GREEN}PASS${NC} (No public IPs - correct!)"
else
  echo -e "${RED}FAIL${NC} - Found $PUBLIC_IP_COUNT instances with public IPs"
  exit 1
fi

# Test 3: Verify NAT Gateway exists
echo -n "3. Checking NAT Gateway... "
NAT_STATE=$(aws ec2 describe-nat-gateways \
  --filter "Name=tag:ManagedBy,Values=ansible" \
  --query 'NatGateways[0].State' \
  --output text)

if [ "$NAT_STATE" == "available" ]; then
  echo -e "${GREEN}PASS${NC} (NAT Gateway available)"
else
  echo -e "${RED}FAIL${NC} - NAT Gateway state: $NAT_STATE"
  exit 1
fi

# Test 4: Verify 2 security groups
echo -n "4. Checking security groups... "
SG_COUNT=$(aws ec2 describe-security-groups \
  --filters "Name=tag:ManagedBy,Values=ansible" \
  --query 'length(SecurityGroups)' \
  --output text)

if [ "$SG_COUNT" -eq 2 ]; then
  echo -e "${GREEN}PASS${NC} (2 security groups found)"
else
  echo -e "${RED}FAIL${NC} - Expected 2 SGs, found $SG_COUNT"
  exit 1
fi

# Test 5: Verify ALB in public subnets
echo -n "5. Checking ALB configuration... "
ALB_SCHEME=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].Scheme' \
  --output text)

if [ "$ALB_SCHEME" == "internet-facing" ]; then
  echo -e "${GREEN}PASS${NC} (ALB is internet-facing)"
else
  echo -e "${RED}FAIL${NC} - ALB scheme: $ALB_SCHEME"
  exit 1
fi

# Test 6: Verify application responds
echo -n "6. Testing application endpoint... "
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)].DNSName' \
  --output text)

HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" http://$ALB_DNS --max-time 10)

if [ "$HTTP_CODE" -eq 200 ]; then
  echo -e "${GREEN}PASS${NC} (HTTP $HTTP_CODE)"
else
  echo -e "${YELLOW}WARN${NC} - HTTP $HTTP_CODE"
fi

echo ""
echo "=========================================="
echo -e "  ${GREEN}✅ All Architecture Tests Passed!${NC}"
echo "=========================================="
echo ""
echo "Architecture Summary:"
echo "  • VPC with 4 subnets (2 public, 2 private)"
echo "  • EC2 instances in private subnets (no public IPs)"
echo "  • NAT Gateway for outbound access"
echo "  • 2 separate security groups (ALB & EC2)"
echo "  • ALB internet-facing in public subnets"
echo ""
```

Make it executable:
```bash
chmod +x scripts/validate_architecture.sh
```

Run validation:
```bash
./scripts/validate_architecture.sh
```

## Integration Tests

### Test Different Scenarios

#### 1. Test with NAT Gateway Disabled
```yaml
# Edit group_vars/all.yml
enable_nat_gateway: false
```

Run provision - instances won't have internet access for updates.

#### 2. Test Different Regions
```yaml
# Edit group_vars/all.yml
aws_region: us-west-2
ami_id: ami-0a38c1c38a15fed74  # Update for region
```

#### 3. Test Instance Recovery
- Terminate one instance manually in console
- Wait for health checks
- Verify ALB continues serving from healthy instance

## Cleanup Verification

After running teardown:

```bash
# Run comprehensive cleanup check
./scripts/check_cleanup.sh

# Manual verification
aws ec2 describe-vpcs --filters "Name=tag:ManagedBy,Values=ansible"
aws ec2 describe-nat-gateways --filter "Name=tag:ManagedBy,Values=ansible"
aws ec2 describe-addresses --filters "Name=tag:ManagedBy,Values=ansible"
aws elbv2 describe-load-balancers --query 'LoadBalancers[?contains(LoadBalancerName, `ansible`)]'

# All should return empty results
```

## Automated Testing

### CI/CD Integration Example

Create `.github/workflows/test.yml`:

```yaml
name: Infrastructure Test

on:
  pull_request:
    branches: [ main ]

jobs:
  syntax-check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Setup Python
        uses: actions/setup-python@v4
        with:
          python-version: '3.10'

      - name: Install dependencies
        run: |
          pip install -r requirements.txt
          ansible-galaxy collection install amazon.aws community.aws

      - name: Syntax check
        run: |
          ansible-playbook playbooks/provision.yml --syntax-check
          ansible-playbook playbooks/deploy.yml --syntax-check
          ansible-playbook playbooks/teardown.yml --syntax-check
```

## Performance Benchmarks

Expected performance metrics:

| Operation | Expected Time | Acceptable Range |
|-----------|---------------|------------------|
| Provision | 6-8 minutes | 5-10 minutes |
| Deploy | 3-4 minutes | 2-6 minutes |
| Teardown | 5-6 minutes | 4-10 minutes |

If operations take longer:
- Check AWS region latency
- Verify NAT Gateway creation time
- Check network connection speed
- Review AWS service availability

## Troubleshooting Test Failures

### Provision Failures

**NAT Gateway creation timeout:**
- Wait longer (can take 3-5 minutes)
- Check EIP allocation succeeded
- Verify no EIP quota exceeded

**Private subnet routing issues:**
- Verify route table associations
- Check NAT Gateway is in "available" state
- Confirm routes point to correct targets

### Deploy Failures

**SSM connection timeout:**
- Verify SSM plugin installed
- Check NAT Gateway allows outbound traffic
- Confirm instances have IAM role for SSM

**Package installation fails:**
- Check NAT Gateway is working
- Test outbound connectivity from instance
- Verify security group allows outbound

### Application Failures

**503 errors from ALB:**
- Check target health status
- Verify Nginx is running on instances
- Wait for health checks to pass

---

**Remember:** Test thoroughly before considering production deployment!
