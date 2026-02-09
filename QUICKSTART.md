# Quick Start Guide

Get your production-ready AWS infrastructure running in 10 minutes!

## Prerequisites Check

```bash
# Verify installations
python3 --version    # Should be 3.8+
ansible --version    # Should be 2.14+
aws --version        # AWS CLI installed
aws sts get-caller-identity  # AWS credentials configured
session-manager-plugin --version  # SSM plugin installed (NEW!)
```

## Quick Setup

### 1. Install Dependencies (2 minutes)

```bash
# Install Python packages


# Install Ansible collections
ansible-galaxy collection install amazon.aws community.aws

# Install AWS Systems Manager Session Manager plugin (NEW - REQUIRED!)
# macOS:
brew install --cask session-manager-plugin

# Linux (Ubuntu/Debian):
curl "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb" -o "session-manager-plugin.deb"
sudo dpkg -i session-manager-plugin.deb

# Verify installation
session-manager-plugin --version
```

### 2. Configure (1 minute)

**Edit `group_vars/all.yml`:**

```yaml
# REQUIRED: Change this line:
key_name: YOUR-KEY-PAIR-NAME  # Your EC2 key pair name

# For us-east-1, keep default AMI:
ami_id: ami-0c02fb55e34e19778

# For other regions, find the correct AMI:
# aws ec2 describe-images --owners amazon --filters "Name=name,Values=al2023-ami-*" --query 'sort_by(Images, &CreationDate)[-1].ImageId' --output text
```

**Note:** With private subnets, SSH access is via AWS Systems Manager (SSM), not direct SSH.

### 3. Create Key Pair (if you don't have one)

```bash
aws ec2 create-key-pair \
  --key-name ansible-tutorial-key \
  --query 'KeyMaterial' \
  --output text > ~/.ssh/ansible-tutorial-key.pem

chmod 400 ~/.ssh/ansible-tutorial-key.pem
```

Update `group_vars/all.yml`:
```yaml
key_name: ansible-tutorial-key
```

### 4. Provision Infrastructure (6-8 minutes)

```bash
ansible-playbook playbooks/provision.yml
```

**What's being created:**
- VPC with DNS support (10.0.0.0/16)
- **2 Public Subnets** for ALB (10.0.1.0/24, 10.0.2.0/24)
- **2 Private Subnets** for EC2 (10.0.10.0/24, 10.0.11.0/24) 🔒
- Internet Gateway
- **NAT Gateway** (for private subnet outbound access) 💰
- Elastic IP for NAT Gateway
- 2 Route Tables (public → IGW, private → NAT)
- 2 Security Groups (ALB & EC2)
- 2 EC2 instances in **private subnets** (NO public IPs) 🔒
- Application Load Balancer in **public subnets**

**Expected output:**
```
Architecture:
  Internet → ALB (public) → EC2 (private)

Load Balancer DNS: ansible-tutorial-alb-XXXXXXXXX.us-east-1.elb.amazonaws.com
```

**Duration:** ~6-8 minutes (NAT Gateway takes extra time)

### 5. Deploy Application (3-4 minutes)

```bash
ansible-playbook playbooks/deploy.yml
```

**What's happening:**
- Connects to instances via **AWS Systems Manager** (SSM) - no SSH keys!
- Updates packages (via NAT Gateway)
- Installs Nginx
- Deploys custom web page
- Starts services

**Note:** Instances are in private subnets, accessed via SSM Session Manager.

### 6. Test It!

```bash
# Get the ALB DNS from provision output
curl http://YOUR-ALB-DNS-NAME

# Or open in browser
open http://YOUR-ALB-DNS-NAME

# Refresh multiple times to see load balancing!
for i in {1..5}; do curl -s http://YOUR-ALB-DNS-NAME | grep Hostname; done
```

**You should see:**
- Beautiful web page with server info
- Different hostnames on refresh (load balancing)
- "Hello from Ansible!" message

### 7. Clean Up (IMPORTANT!)

```bash
# When done, delete all resources
ansible-playbook playbooks/teardown.yml
```

Type `yes` when prompted.

**What gets deleted:**
- Application Load Balancer
- Target Group
- EC2 Instances
- Security Groups (2)
- **NAT Gateway**
- **Elastic IP**
- Internet Gateway
- Subnets (4)
- Route Tables (2)
- VPC

**Duration:** ~5-6 minutes

## Common Issues

### "Session Manager plugin not found"
**Solution:**
```bash
# macOS
brew install --cask session-manager-plugin

# Linux
curl "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb" -o "session-manager-plugin.deb"
sudo dpkg -i session-manager-plugin.deb

# Verify
session-manager-plugin --version
```

### "Key pair does not exist"
**Solution:**
- Create the key pair first (see step 3)
- Update `key_name` in `group_vars/all.yml`

### "Cannot locate credentials"
**Solution:**
```bash
aws configure
# Enter your AWS Access Key ID and Secret Access Key
```

### "No module named boto3"
**Solution:**
```bash
pip install boto3 botocore
```

### "AMI does not exist"
**Solution:**
- You're using a different region
- Find the correct AMI:
```bash
aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-*" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text
```

### "Cannot connect to instances"
**Remember:** Instances are in **private subnets** with NO public IPs.
- ❌ Don't try to SSH directly (won't work)
- ✅ Use the deploy playbook (uses SSM automatically)
- ✅ Or connect manually via SSM:
```bash
INSTANCE_ID=$(aws ec2 describe-instances --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" --query 'Reservations[0].Instances[0].InstanceId' --output text)
aws ssm start-session --target $INSTANCE_ID
```

## What Just Happened?

You created a **production-ready AWS infrastructure** following best practices:

**Network Architecture:**
- ✅ 1 VPC with Multi-AZ deployment
- ✅ 2 **Public Subnets** (for internet-facing ALB)
- ✅ 2 **Private Subnets** (for secure EC2 instances) 🔒
- ✅ 1 Internet Gateway (public internet access)
- ✅ 1 **NAT Gateway** (private subnet outbound) 💰
- ✅ 2 Route Tables (public & private routing)

**Security:**
- ✅ 2 **Separate Security Groups** (ALB & EC2)
- ✅ EC2 instances in private subnets (NO public IPs) 🔒
- ✅ Only ALB exposed to internet (minimal attack surface)
- ✅ AWS Systems Manager access (no SSH keys required)

**Application:**
- ✅ 2 EC2 instances running Nginx (Multi-AZ)
- ✅ 1 Application Load Balancer (high availability)
- ✅ Health checks and automatic failover
- ✅ Production-ready web application

**Total Resources:** 16 AWS resources created

## Architecture Overview

```
Internet
   ↓
Internet Gateway
   ↓
PUBLIC SUBNETS (ALB) ← You are here (internet-facing)
   ↓
Application Load Balancer
   ↓
PRIVATE SUBNETS (EC2) ← Secure backend (no public IPs)
   ↓
EC2 Instances (Nginx)
   ↓ (outbound only)
NAT Gateway → Internet (for updates)
```

## Security Highlights

🔒 **Why This Architecture is Secure:**

1. **Private Subnets**: EC2 instances have NO public IPs (cannot be reached from internet)
2. **Defense in Depth**: Separate security groups for ALB and EC2
3. **Minimal Attack Surface**: Only ALB is internet-facing
4. **Secure Access**: AWS SSM (no SSH keys, audit logging)
5. **Outbound Control**: NAT Gateway for one-way internet access

## Cost Warning ⚠️

**Free Tier Eligible Components:**
- EC2 instances (750 hours/month for 12 months)
- ALB (750 hours/month for 12 months)

**NOT Free Tier (Always Charged):**
- **NAT Gateway: ~$0.045/hour = ~$32/month** 💰

**Total Costs:**
- **Within Free Tier:** ~$32/month (NAT Gateway only)
- **Outside Free Tier:** ~$65/month if running 24/7

**Why NAT Gateway?**
- Required for EC2 instances in private subnets to download updates
- AWS best practice for production environments
- Worth the cost for enhanced security

**Always clean up when done:**
```bash
ansible-playbook playbooks/teardown.yml
```

## Next Steps

- Read the full [README.md](README.md) for detailed explanations
- Explore the architecture in AWS Console
- Understand the security groups configuration
- Learn about AWS Systems Manager Session Manager
- Try adding HTTPS support with ACM
- Implement Auto Scaling Groups
- Add RDS database in private subnets

## Quick Commands Reference

```bash
# Deploy everything
ansible-playbook playbooks/provision.yml
ansible-playbook playbooks/deploy.yml

# Connect to instance via SSM
INSTANCE_ID=$(aws ec2 describe-instances --filters "Name=tag:ManagedBy,Values=ansible" --query 'Reservations[0].Instances[0].InstanceId' --output text)
aws ssm start-session --target $INSTANCE_ID

# Check NAT Gateway status
aws ec2 describe-nat-gateways --filter "Name=tag:ManagedBy,Values=ansible"

# Verify instances have NO public IPs
aws ec2 describe-instances --filters "Name=tag:ManagedBy,Values=ansible" --query 'Reservations[*].Instances[*].[InstanceId,PublicIpAddress,PrivateIpAddress]' --output table

# Clean up everything
ansible-playbook playbooks/teardown.yml
```

## Success Criteria ✅

Your deployment is successful if:
- ✅ ALB DNS returns "Hello from Ansible!" page
- ✅ Refreshing shows different hostnames (load balancing works)
- ✅ EC2 instances have NO public IPs (check AWS Console)
- ✅ NAT Gateway shows "available" state
- ✅ All 16 resources visible in AWS Console

## Learning Outcomes

After this quick start, you now know:
- ✅ How to implement AWS best practices (public/private subnets)
- ✅ How NAT Gateway enables private subnet internet access
- ✅ How to use AWS Systems Manager for secure access
- ✅ How to deploy highly-available applications
- ✅ How to implement defense-in-depth security
- ✅ How to use Ansible for Infrastructure as Code

---

**🎉 Congratulations!** You've deployed a production-ready AWS infrastructure following security best practices!
