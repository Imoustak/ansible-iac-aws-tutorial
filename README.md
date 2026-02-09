# Ansible AWS Infrastructure as Code Tutorial

A comprehensive, beginner-friendly tutorial that demonstrates how to use Ansible to provision AWS infrastructure and deploy a web application. This project creates a complete, production-ready setup with a VPC, EC2 instances, and an Application Load Balancer.

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Prerequisites](#prerequisites)
- [AWS Setup](#aws-setup)
- [Installation](#installation)
- [Configuration](#configuration)
- [Usage](#usage)
- [Project Structure](#project-structure)
- [What Gets Created](#what-gets-created)
- [Cleanup](#cleanup)
- [Troubleshooting](#troubleshooting)
- [Cost Considerations](#cost-considerations)
- [Learning Resources](#learning-resources)

## Overview

This project demonstrates Infrastructure as Code (IaC) using Ansible to:

- Provision a complete AWS networking stack following **AWS best practices**
- Create **public subnets** for internet-facing load balancer
- Create **private subnets** for EC2 instances (no direct internet access)
- Set up NAT Gateway for secure outbound connectivity
- Configure EC2 instances across multiple availability zones
- Deploy Application Load Balancer for high availability
- Install and configure Nginx web servers
- Implement layered security with separate security groups

Perfect for learning Ansible, AWS, and secure Infrastructure as Code concepts!

## Architecture

### Overview

This tutorial implements **AWS best practices** for a secure, highly-available web application:

- **Public Subnets**: Host internet-facing Application Load Balancer
- **Private Subnets**: Host EC2 instances with no direct internet access
- **NAT Gateway**: Allows private instances to access internet for updates
- **Multi-AZ Deployment**: Resources spread across 2 availability zones
- **Layered Security**: Separate security groups for ALB and EC2

### Architecture Diagram

```
                              Internet
                                 │
                                 │
                        ┌────────▼─────────┐
                        │ Internet Gateway │
                        └────────┬─────────┘
                                 │
                       ┌─────────▼──────────┐
                       │  VPC (10.0.0.0/16)  │
                       └─────────┬──────────┘
                                 │
                 ┌───────────────┴───────────────┐
                 │                               │
     ┌───────────▼──────────┐        ┌──────────▼───────────┐
     │  Public Subnet 1     │        │   Public Subnet 2    │
     │  (10.0.1.0/24)       │        │   (10.0.2.0/24)      │
     │  us-east-1a          │        │   us-east-1b         │
     └───────────┬──────────┘        └──────────┬───────────┘
                 │                               │
                 └──────────┬────────────────────┘
                            │
                   ┌────────▼─────────┐
                   │  Application     │
                   │  Load Balancer   │
                   │  (Internet-      │
                   │   Facing)        │
                   └────────┬─────────┘
                            │
                 ┌──────────┴───────────┐
                 │                      │
     ┌───────────▼──────────┐   ┌──────▼────────────────┐
     │  Private Subnet 1    │   │  Private Subnet 2     │
     │  (10.0.10.0/24)      │   │  (10.0.11.0/24)       │
     │  us-east-1a          │   │  us-east-1b           │
     │                      │   │                       │
     │  ┌────────────────┐  │   │  ┌─────────────────┐ │
     │  │ EC2 Instance 1 │  │   │  │ EC2 Instance 2  │ │
     │  │ (Nginx)        │  │   │  │ (Nginx)         │ │
     │  │ No Public IP   │  │   │  │ No Public IP    │ │
     │  └───────┬────────┘  │   │  └────────┬────────┘ │
     └──────────┼───────────┘   └───────────┼──────────┘
                │                           │
                └───────────┬───────────────┘
                            │
                   ┌────────▼─────────┐
                   │   NAT Gateway    │
                   │  (for outbound   │
                   │   traffic only)  │
                   └────────┬─────────┘
                            │
                            ▼
                        Internet
                    (updates/packages)
```

### Traffic Flow

**Inbound (User Traffic):**
1. User accesses application via ALB DNS name
2. ALB (in public subnets) receives request
3. ALB forwards to EC2 instance in private subnet
4. EC2 instance processes request and responds
5. Response flows back through ALB to user

**Outbound (Updates/Packages):**
1. EC2 instance initiates outbound connection
2. Traffic routed to NAT Gateway (in public subnet)
3. NAT Gateway forwards to Internet via Internet Gateway
4. Responses flow back through NAT Gateway to EC2

### Security Architecture

**Defense in Depth:**

| Layer | Component | Security Measure |
|-------|-----------|------------------|
| Network | Private Subnets | EC2 instances have no public IPs |
| Network | Public Subnets | Only ALB exposed to internet |
| Network | NAT Gateway | One-way outbound access only |
| Firewall | ALB Security Group | HTTP/HTTPS from 0.0.0.0/0 |
| Firewall | EC2 Security Group | HTTP from ALB only, SSH from VPC only |
| Access | AWS Systems Manager | No SSH keys required, session logging |
| Routing | Route Tables | Separate tables for public/private subnets |

**Security Group Rules:**

*ALB Security Group (Internet-Facing):*
- **Inbound**: Port 80 (HTTP) from 0.0.0.0/0
- **Inbound**: Port 443 (HTTPS) from 0.0.0.0/0
- **Outbound**: All traffic

*EC2 Security Group (Private):*
- **Inbound**: Port 80 (HTTP) from ALB Security Group only
- **Inbound**: Port 22 (SSH) from VPC CIDR (10.0.0.0/16) only
- **Outbound**: All traffic (via NAT Gateway)

## Prerequisites

Before you begin, ensure you have the following installed and configured:

### Required Software

1. **Python 3.8 or higher**
   ```bash
   python3 --version
   ```

2. **AWS CLI** - [Installation Guide](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
   ```bash
   aws --version
   ```

3. **Ansible 2.14 or higher**
   ```bash
   ansible --version
   ```

4. **AWS Systems Manager Session Manager Plugin** - [Installation Guide](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html)

   This plugin enables secure access to EC2 instances in private subnets without SSH keys.

   ```bash
   # macOS
   brew install --cask session-manager-plugin

   # Linux (Ubuntu/Debian)
   curl "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb" -o "session-manager-plugin.deb"
   sudo dpkg -i session-manager-plugin.deb

   # Verify installation
   session-manager-plugin --version
   ```

### AWS Account Requirements

- Active AWS account
- IAM user with programmatic access
- AWS credentials configured locally
- EC2 key pair (optional but recommended - instances use AWS SSM for access)

## AWS Setup

### Step 1: Create IAM User

1. Log in to AWS Console
2. Navigate to **IAM** → **Users** → **Create user**
3. User name: `ansible-tutorial-user`
4. Enable **Programmatic access**
5. Attach the following policies:
   - `AmazonEC2FullAccess`
   - `AmazonVPCFullAccess`
   - `ElasticLoadBalancingFullAccess`

   **Note:** These are broad permissions for tutorial purposes. In production, use more restrictive policies.

6. Save the **Access Key ID** and **Secret Access Key**

### Step 2: Configure AWS Credentials

Create or update `~/.aws/credentials`:

```ini
[default]
aws_access_key_id = YOUR_ACCESS_KEY_ID
aws_secret_access_key = YOUR_SECRET_ACCESS_KEY
```

Create or update `~/.aws/config`:

```ini
[default]
region = us-east-1
output = json
```

Verify configuration:

```bash
aws sts get-caller-identity
```

### Step 3: Create EC2 Key Pair

**Option 1: Using AWS Console**

1. Navigate to **EC2** → **Key Pairs** → **Create key pair**
2. Name: `ansible-tutorial-key`
3. Key pair type: **RSA**
4. Private key format: **.pem**
5. Click **Create key pair**
6. Save the downloaded `.pem` file to `~/.ssh/`
7. Set correct permissions:
   ```bash
   chmod 400 ~/.ssh/ansible-tutorial-key.pem
   ```

**Option 2: Using AWS CLI**

```bash
aws ec2 create-key-pair \
  --key-name ansible-tutorial-key \
  --query 'KeyMaterial' \
  --output text > ~/.ssh/ansible-tutorial-key.pem

chmod 400 ~/.ssh/ansible-tutorial-key.pem
```

## Installation

### Step 1: Clone Repository

```bash
git clone <repository-url>
cd ansible-aws-iac
```

### Step 2: Install Python Dependencies

```bash
pip3 install -r requirements.txt
```

Or using a virtual environment (recommended):

```bash
python3 -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate
pip install -r requirements.txt
```

### Step 3: Install Ansible Collections

```bash
ansible-galaxy collection install amazon.aws
ansible-galaxy collection install community.aws
```

## Configuration

### Step 1: Update Variables

Edit `group_vars/all.yml` and customize the following:

```yaml
# REQUIRED: Update this to your key pair name
key_name: ansible-tutorial-key

# AWS Region (change if needed)
aws_region: us-east-1

# AMI ID - Update for your region if not using us-east-1
# Find latest Amazon Linux 2023 AMI:
# aws ec2 describe-images --owners amazon --filters "Name=name,Values=al2023-ami-*" --query 'sort_by(Images, &CreationDate)[-1].ImageId'
ami_id: ami-0c02fb55e34e19778
```

### Step 2: Update Ansible Configuration (Optional)

Edit `ansible.cfg` to update the SSH key path:

```ini
private_key_file = ~/.ssh/ansible-tutorial-key.pem
```

### Step 3: Find the Correct AMI (if not using us-east-1)

```bash
aws ec2 describe-images \
  --owners amazon \
  --filters "Name=name,Values=al2023-ami-*" \
  --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
  --output text \
  --region YOUR_REGION
```

Update the `ami_id` in `group_vars/all.yml` with the returned value.

## Usage

### Step 1: Provision Infrastructure

This creates all AWS resources following AWS best practices:

```bash
ansible-playbook playbooks/provision.yml
```

**What happens:**
- Creates VPC with DNS support (10.0.0.0/16)
- Creates 2 **public subnets** for ALB (10.0.1.0/24, 10.0.2.0/24)
- Creates 2 **private subnets** for EC2 (10.0.10.0/24, 10.0.11.0/24)
- Sets up Internet Gateway for public subnet internet access
- Creates **NAT Gateway** in public subnet for private subnet outbound access
- Allocates Elastic IP for NAT Gateway
- Configures route tables (public → IGW, private → NAT Gateway)
- Creates **ALB Security Group** (allows HTTP/HTTPS from internet)
- Creates **EC2 Security Group** (allows HTTP from ALB only)
- Launches 2 EC2 instances in **private subnets** (no public IPs)
- Creates Application Load Balancer in **public subnets**
- Creates target group and registers instances

**Expected output:**
```
PLAY RECAP *********************************************************************
localhost                  : ok=35   changed=20   unreachable=0    failed=0

Architecture:
  Internet → ALB (public) → EC2 (private)

Load Balancer DNS: ansible-tutorial-alb-XXXXXXXXX.us-east-1.elb.amazonaws.com
```

**Duration:** ~6-8 minutes (NAT Gateway creation takes extra time)

### Step 2: Deploy Application

This installs and configures Nginx on the EC2 instances in private subnets:

```bash
ansible-playbook playbooks/deploy.yml
```

**What happens:**
- Connects to instances via **AWS Systems Manager** (SSM) - no SSH keys needed!
- Waits for SSM agent to be available
- Updates package manager (via NAT Gateway)
- Installs Nginx
- Deploys custom HTML page
- Configures and starts Nginx service

**Expected output:**
```
PLAY RECAP *********************************************************************
<instance-1-private-ip>   : ok=12   changed=8    unreachable=0    failed=0
<instance-2-private-ip>   : ok=12   changed=8    unreachable=0    failed=0

Connection Method: AWS Systems Manager (SSM)
Security: Instances in private subnets (no public IPs)
```

**Duration:** ~3-4 minutes

**Note:** Instances are accessed via AWS Systems Manager Session Manager, not SSH. This provides secure, auditable access without managing SSH keys or bastion hosts.

### Step 3: Access Your Application

1. Get the Load Balancer DNS name from the provision output
2. Open in browser: `http://<ALB-DNS-NAME>`
3. Refresh multiple times to see different instances responding (load balancing in action!)

**Example:**
```bash
curl http://ansible-tutorial-alb-1234567890.us-east-1.elb.amazonaws.com
```

### Step 4: Verify in AWS Console

1. **EC2 Dashboard:**
   - 2 running instances in private subnets (no public IPs)
   - Both instances showing "running" status
   - Instances tagged with your project name

2. **Load Balancers:**
   - Application Load Balancer active in public subnets
   - Target group with 2 healthy targets
   - ALB DNS name accessible from internet

3. **VPC Dashboard:**
   - VPC with CIDR 10.0.0.0/16
   - **4 subnets**: 2 public (10.0.1.0/24, 10.0.2.0/24), 2 private (10.0.10.0/24, 10.0.11.0/24)
   - Internet Gateway attached
   - **NAT Gateway** in public subnet (active state)
   - 2 route tables (public → IGW, private → NAT Gateway)

4. **Security Groups:**
   - **ALB Security Group**: Allows HTTP/HTTPS from internet
   - **EC2 Security Group**: Allows HTTP from ALB only

5. **Systems Manager:**
   - Session Manager → Connect to instances without SSH keys
   - Fleet Manager → View managed instances

## Project Structure

```
ansible-aws-iac/
├── ansible.cfg                    # Ansible configuration
├── README.md                      # This file
├── requirements.txt               # Python dependencies
├── .gitignore                     # Git ignore rules
│
├── inventory/
│   └── aws_ec2.yml                # Dynamic EC2 inventory plugin
│
├── group_vars/
│   └── all.yml                    # Centralized variables
│
├── roles/
│   ├── vpc/                       # VPC and networking setup
│   │   ├── defaults/main.yml      # Default variables
│   │   └── tasks/main.yml         # VPC creation tasks
│   │
│   ├── security_group/            # Security group configuration
│   │   ├── defaults/main.yml
│   │   └── tasks/main.yml
│   │
│   ├── ec2/                       # EC2 instance provisioning
│   │   ├── defaults/main.yml
│   │   └── tasks/main.yml
│   │
│   ├── alb/                       # Application Load Balancer
│   │   ├── defaults/main.yml
│   │   └── tasks/main.yml
│   │
│   └── webapp/                    # Nginx deployment
│       ├── tasks/main.yml         # Installation and configuration
│       ├── handlers/main.yml      # Service restart handlers
│       ├── templates/
│       │   └── index.html.j2      # Dynamic HTML template
│       └── files/
│           └── nginx.conf         # Nginx configuration
│
└── playbooks/
    ├── provision.yml              # Infrastructure provisioning
    ├── deploy.yml                 # Application deployment
    └── teardown.yml               # Resource cleanup
```

## What Gets Created

### AWS Resources

| Resource Type | Name/Count | Location | Purpose |
|--------------|------------|----------|---------|
| VPC | ansible-tutorial-vpc | N/A | Isolated network environment (10.0.0.0/16) |
| Public Subnets | 2 subnets | us-east-1a, us-east-1b | Host ALB (10.0.1.0/24, 10.0.2.0/24) |
| Private Subnets | 2 subnets | us-east-1a, us-east-1b | Host EC2 instances (10.0.10.0/24, 10.0.11.0/24) |
| Internet Gateway | vpc-igw | N/A | Internet connectivity for public subnets |
| NAT Gateway | nat-gateway | Public Subnet 1 | Outbound internet for private subnets |
| Elastic IP | 1 EIP | NAT Gateway | Static IP for NAT Gateway |
| Public Route Table | public-rt | N/A | Routes traffic to Internet Gateway |
| Private Route Table | private-rt | N/A | Routes traffic to NAT Gateway |
| ALB Security Group | ansible-tutorial-alb-sg | VPC | Firewall for ALB (internet-facing) |
| EC2 Security Group | ansible-tutorial-ec2-sg | VPC | Firewall for EC2 (private) |
| EC2 Instances | 2 t2.micro instances | Private Subnets | Nginx web servers (no public IPs) |
| Target Group | ansible-tutorial-tg | VPC | ALB target registration |
| Application Load Balancer | ansible-tutorial-alb | Public Subnets | Distribute traffic |

**Total Resources: 16 AWS resources created**

### Security Group Rules

**ALB Security Group (Internet-Facing):**

| Type | Protocol | Port | Source | Description |
|------|----------|------|--------|-------------|
| Inbound | TCP | 80 | 0.0.0.0/0 | HTTP traffic from internet |
| Inbound | TCP | 443 | 0.0.0.0/0 | HTTPS traffic from internet |
| Outbound | All | All | 0.0.0.0/0 | All outbound traffic |

**EC2 Security Group (Private Instances):**

| Type | Protocol | Port | Source | Description |
|------|----------|------|--------|-------------|
| Inbound | TCP | 80 | ALB Security Group | HTTP from ALB only |
| Inbound | TCP | 22 | VPC CIDR (10.0.0.0/16) | SSH from within VPC only |
| Outbound | All | All | 0.0.0.0/0 | All outbound (via NAT Gateway) |

**Security Benefits:**
- ✅ EC2 instances have no public IPs (private subnets)
- ✅ EC2 can only receive HTTP traffic from ALB
- ✅ ALB is the only internet-facing component
- ✅ Layered security with separate security groups
- ✅ Access via AWS Systems Manager (no SSH keys required)

## Cleanup

### Remove All Resources

When you're done with the tutorial, delete all AWS resources to avoid charges:

```bash
ansible-playbook playbooks/teardown.yml
```

**You will be prompted to confirm:**
```
Are you sure you want to DELETE all AWS resources? (yes/no): yes
```

**What gets deleted:**
1. Application Load Balancer
2. Target Group
3. EC2 Instances (2)
4. EC2 Security Group
5. ALB Security Group
6. NAT Gateway
7. Elastic IP
8. Internet Gateway
9. Private Subnets (2)
10. Public Subnets (2)
11. Private Route Table
12. Public Route Table
13. VPC

**Duration:** ~3-5 minutes

### Verify Cleanup

1. Check AWS Console:
   - EC2 Dashboard → No running instances
   - VPC Dashboard → No custom VPCs
   - Load Balancers → No ALBs

2. Check for any remaining resources that might incur charges

## Troubleshooting

### Common Issues

#### 1. "No module named 'boto3'"

**Solution:**
```bash
pip install boto3 botocore
```

#### 2. "Unable to locate credentials"

**Solution:**
- Verify AWS credentials file exists: `cat ~/.aws/credentials`
- Run: `aws configure`
- Check permissions on credentials file: `chmod 600 ~/.aws/credentials`

#### 3. "Key pair 'your-key-pair-name' does not exist"

**Solution:**
- Create the key pair in AWS (see AWS Setup section)
- Update `key_name` in `group_vars/all.yml`
- Verify: `aws ec2 describe-key-pairs --key-names YOUR_KEY_NAME`

#### 4. "The image id '[ami-xxxxx]' does not exist"

**Solution:**
- AMI IDs are region-specific
- Find correct AMI for your region:
  ```bash
  aws ec2 describe-images \
    --owners amazon \
    --filters "Name=name,Values=al2023-ami-*" \
    --query 'sort_by(Images, &CreationDate)[-1].ImageId' \
    --output text
  ```
- Update `ami_id` in `group_vars/all.yml`

#### 5. "Cannot exceed more than 2 VPCs in this region"

**Solution:**
- Delete unused VPCs in AWS Console
- Or request a limit increase from AWS Support
- Free tier allows 5 VPCs per region

#### 6. SSM connection timeout during deployment

**Solution:**
- Instances are in private subnets and use AWS Systems Manager (SSM), not SSH
- Verify SSM plugin is installed: `session-manager-plugin --version`
- Wait a few minutes for SSM agent to initialize on instances
- Check NAT Gateway is active (instances need outbound internet for SSM)
- Verify instances have `AmazonSSMManagedInstanceCore` IAM role (auto-attached by Amazon Linux 2023)
- Check Systems Manager → Fleet Manager in AWS Console to see if instances are managed

#### 7. "Target group has no registered targets"

**Solution:**
- This is usually temporary during provisioning
- Wait 2-3 minutes for health checks to pass
- Check EC2 instances are running: `aws ec2 describe-instances`

#### 8. Load balancer returns 503 error

**Solution:**
- Run the deploy playbook: `ansible-playbook playbooks/deploy.yml`
- Wait for target health checks to pass (2-3 minutes)
- Verify Nginx is running on instances

#### 9. "Session Manager plugin not found"

**Solution:**
- Install the Session Manager plugin:
  ```bash
  # macOS
  brew install --cask session-manager-plugin

  # Linux
  curl "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb" -o "session-manager-plugin.deb"
  sudo dpkg -i session-manager-plugin.deb
  ```
- Verify: `session-manager-plugin --version`
- Restart terminal/shell after installation

#### 10. NAT Gateway creation slow or failing

**Solution:**
- NAT Gateway creation takes 2-3 minutes - be patient
- Verify Elastic IP was allocated successfully
- Check you haven't exceeded EIP limits (5 per region by default)
- If creation fails, run teardown and try again
- Check AWS Service Health Dashboard for NAT Gateway issues in your region

#### 11. Instances can't download packages (yum/dnf fails)

**Solution:**
- Verify NAT Gateway is in "available" state:
  ```bash
  aws ec2 describe-nat-gateways --filter "Name=tag:ManagedBy,Values=ansible"
  ```
- Check private route table points to NAT Gateway
- Verify NAT Gateway has Elastic IP attached
- Check EC2 security group allows outbound traffic
- Test connectivity from instance via SSM:
  ```bash
  # Connect to instance
  INSTANCE_ID=$(aws ec2 describe-instances --filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" --query 'Reservations[0].Instances[0].InstanceId' --output text)
  aws ssm start-session --target $INSTANCE_ID

  # Test internet connectivity
  ping -c 3 8.8.8.8
  curl -I https://www.amazon.com
  ```

#### 12. Can't connect to instances even though they're running

**Solution:**
- **Remember**: Instances are in private subnets with NO public IPs
- **Don't try to SSH directly** - it won't work (no public IP)
- Use AWS Systems Manager Session Manager:
  ```bash
  # List instances
  aws ec2 describe-instances --filters "Name=tag:ManagedBy,Values=ansible"

  # Connect via SSM
  INSTANCE_ID=i-xxxxx  # Replace with your instance ID
  aws ssm start-session --target $INSTANCE_ID
  ```
- Or use the deploy playbook which uses SSM automatically

### Debug Mode

Run playbooks with verbose output:

```bash
# Level 1 verbosity
ansible-playbook playbooks/provision.yml -v

# Level 2 verbosity (more details)
ansible-playbook playbooks/provision.yml -vv

# Level 3 verbosity (debug level)
ansible-playbook playbooks/provision.yml -vvv
```

### Check AWS Resource Quotas

```bash
# Check VPC quota
aws service-quotas get-service-quota \
  --service-code vpc \
  --quota-code L-F678F1CE

# Check EC2 instance quota
aws service-quotas get-service-quota \
  --service-code ec2 \
  --quota-code L-1216C47A
```

## Cost Considerations

### Free Tier Eligibility

This tutorial uses AWS Free Tier eligible resources where available:

- **EC2:** 750 hours/month of t2.micro instances (first 12 months) ✅ Free Tier
- **VPC:** No charge for VPC, subnets, route tables ✅ Always Free
- **Data Transfer:** 15 GB of outbound data transfer ✅ Free Tier
- **Load Balancer:** 750 hours/month of ALB (first 12 months) ✅ Free Tier
- **NAT Gateway:** ~$0.045/hour (~$32/month) ⚠️ **NOT Free Tier**

### Expected Costs (if outside Free Tier)

Approximate hourly costs (us-east-1):

| Resource | Quantity | Cost/Hour | Daily Cost | Monthly Cost |
|----------|----------|-----------|------------|--------------|
| t2.micro instances | 2 | $0.0116 | $0.56 | ~$17 |
| Application Load Balancer | 1 | $0.0225 | $0.54 | ~$16 |
| **NAT Gateway** | **1** | **$0.045** | **$1.08** | **~$32** |
| Elastic IP | 1 | $0.00 | $0.00 | Free (while attached) |
| **Total** | - | **~$0.079** | **~$2.18** | **~$65** |

**Important Notes:**
- **Within Free Tier:** ~$32/month (NAT Gateway only)
- **Outside Free Tier:** ~$65/month if running 24/7
- NAT Gateway is the most expensive component (~50% of total cost)
- NAT Gateway charges apply even within free tier period

### NAT Gateway Cost Optimization

The NAT Gateway provides secure outbound internet access for private instances but adds significant cost. Options:

**Option 1: Keep NAT Gateway (Recommended for Production)**
- ✅ Secure architecture (AWS best practice)
- ✅ Instances can download updates/packages
- ✅ Production-ready setup
- ⚠️ Cost: ~$32/month

**Option 2: Disable NAT Gateway (Cost Savings)**
- Edit `group_vars/all.yml`: Set `enable_nat_gateway: false`
- ⚠️ Instances cannot access internet (no updates)
- ⚠️ Deployment requires pre-baked AMI or VPC endpoints
- ✅ Saves ~$32/month

**Option 3: Use VPC Endpoints (Advanced)**
- Configure VPC endpoints for S3, ECR, SSM, etc.
- Reduces NAT Gateway data transfer costs
- Still requires NAT Gateway for general internet access

### Cost Saving Tips

1. **Run teardown when not using:**
   ```bash
   ansible-playbook playbooks/teardown.yml
   ```

2. **Use AWS Cost Explorer** to monitor spending

3. **Set up billing alerts:**
   - AWS Console → Billing → Budgets
   - Create alert for $1-5 threshold

4. **Stop instances instead of terminating** (for testing):
   ```bash
   aws ec2 stop-instances --instance-ids i-xxxxx i-yyyyy
   ```

### Important: Always Run Teardown

**DO NOT FORGET** to run the teardown playbook when finished to avoid unexpected charges!

## Why This Architecture?

### AWS Best Practices Implemented

This tutorial follows the **AWS Well-Architected Framework** with these key practices:

#### 1. **Security - Defense in Depth**

**Private Subnets for Application Layer:**
- ✅ EC2 instances have NO public IP addresses
- ✅ Instances cannot be directly accessed from the internet
- ✅ Reduced attack surface (only ALB is internet-facing)
- ✅ Follows AWS Security Best Practices

**Layered Security Groups:**
- ✅ Separate security groups for ALB and EC2
- ✅ ALB SG: Allows internet traffic (HTTP/HTTPS)
- ✅ EC2 SG: Only allows traffic from ALB (not internet)
- ✅ Principle of least privilege

**Secure Access:**
- ✅ AWS Systems Manager Session Manager (no SSH keys)
- ✅ IAM-based access control
- ✅ Session logging and auditing
- ✅ No bastion hosts required

#### 2. **Reliability - High Availability**

- ✅ **Multi-AZ deployment** across 2 availability zones
- ✅ **Auto-healing** via health checks and ALB
- ✅ **NAT Gateway** for reliable outbound connectivity
- ✅ **Redundant subnets** in each AZ

#### 3. **Operational Excellence**

- ✅ **Infrastructure as Code** with Ansible (repeatable, version-controlled)
- ✅ **Automated deployment** (no manual configuration)
- ✅ **Resource tagging** for tracking and cost allocation
- ✅ **Centralized configuration** via variables

#### 4. **Performance Efficiency**

- ✅ **Load balancing** distributes traffic evenly
- ✅ **Multi-AZ** reduces latency for users
- ✅ **NAT Gateway** provides high-bandwidth outbound access
- ✅ Right-sized instances for the workload

#### 5. **Cost Optimization**

- ✅ **t2.micro instances** (free tier eligible)
- ✅ **Single NAT Gateway** (not one per AZ - cost savings)
- ✅ **Automated teardown** prevents forgotten resources
- ✅ **Resource tagging** enables cost tracking

### Architecture Comparison

| Aspect | Basic Setup | This Tutorial (Best Practice) |
|--------|-------------|-------------------------------|
| EC2 Location | Public subnets | **Private subnets** ✅ |
| EC2 Public IPs | Yes | **No** ✅ |
| Internet Access | Direct via IGW | **Via NAT Gateway** ✅ |
| Security Groups | 1 shared | **2 separate (ALB & EC2)** ✅ |
| Attack Surface | Large (EC2 exposed) | **Minimal (ALB only)** ✅ |
| Access Method | SSH with keys | **AWS SSM (no keys)** ✅ |
| Production Ready | ⚠️ Needs hardening | **✅ Ready** |
| AWS WAF Ready | No | **Yes** (ALB supports WAF) |
| Compliance | Basic | **Enhanced** (meets many standards) |

### Real-World Use Cases

This architecture is suitable for:

- **Web Applications**: E-commerce, SaaS, content sites
- **API Services**: RESTful APIs, microservices
- **Corporate Applications**: Internal tools, dashboards
- **Startups**: MVP to production-ready
- **Learning/Training**: Production-grade practices

### What You've Learned

By completing this tutorial, you now understand:

1. ✅ **VPC Networking**: Public vs private subnets, route tables, NAT
2. ✅ **Security**: Layered security groups, private instances, SSM access
3. ✅ **Load Balancing**: ALB configuration, target groups, health checks
4. ✅ **High Availability**: Multi-AZ deployment, redundancy
5. ✅ **Infrastructure as Code**: Ansible, idempotency, automation
6. ✅ **AWS Best Practices**: Well-Architected Framework principles
7. ✅ **Cost Management**: Resource tagging, cost optimization, teardown

## Learning Resources

### Ansible Documentation

- [Ansible Official Docs](https://docs.ansible.com/)
- [Ansible AWS Modules](https://docs.ansible.com/ansible/latest/collections/amazon/aws/)
- [Ansible Best Practices](https://docs.ansible.com/ansible/latest/user_guide/playbooks_best_practices.html)

### AWS Documentation

- [AWS VPC Guide](https://docs.aws.amazon.com/vpc/latest/userguide/)
- [AWS EC2 User Guide](https://docs.aws.amazon.com/ec2/)
- [Elastic Load Balancing](https://docs.aws.amazon.com/elasticloadbalancing/)

### Next Steps

After completing this tutorial, try:

1. **Add HTTPS support** using AWS Certificate Manager
2. **Implement Auto Scaling** for automatic instance management
3. **Add RDS database** for persistent storage
4. **Create private subnets** for multi-tier architecture
5. **Implement CloudWatch monitoring** and alarms
6. **Use Ansible Vault** to encrypt sensitive variables
7. **Create a CI/CD pipeline** with GitHub Actions

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Acknowledgments

- Ansible community for excellent AWS modules
- AWS documentation team
- Open source contributors

---

**Happy Infrastructure Coding! 🚀**

For questions or issues, please open a GitHub issue or contact the maintainers.
