.PHONY: help install provision deploy teardown check clean all

help: ## Show this help message
	@echo 'Usage: make [target]'
	@echo ''
	@echo 'Available targets:'
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

install: ## Install all dependencies
	@echo "Installing Python dependencies..."
	pip install -r requirements.txt
	@echo "Installing Ansible collections..."
	ansible-galaxy collection install amazon.aws community.aws
	@echo "✅ Installation complete!"

check: ## Verify AWS credentials and configuration
	@echo "Checking AWS credentials..."
	aws sts get-caller-identity
	@echo ""
	@echo "Checking Ansible version..."
	ansible --version | head -n 1
	@echo ""
	@echo "Checking Python version..."
	python3 --version
	@echo ""
	@echo "✅ All checks passed!"

provision: ## Provision AWS infrastructure
	@echo "🚀 Provisioning AWS infrastructure..."
	ansible-playbook playbooks/provision.yml

deploy: ## Deploy web application to EC2 instances
	@echo "🚀 Deploying web application..."
	ansible-playbook playbooks/deploy.yml

teardown: ## Destroy all AWS resources (requires confirmation)
	@echo "⚠️  Warning: This will DELETE all AWS resources!"
	ansible-playbook playbooks/teardown.yml

all: install provision deploy ## Install dependencies, provision infrastructure, and deploy application
	@echo "✅ Complete setup finished!"

clean: ## Remove local cache and temporary files
	@echo "Cleaning up local files..."
	rm -rf .ansible/
	rm -rf __pycache__/
	rm -f *.retry
	rm -f .infrastructure_state.yml
	find . -type f -name '*.pyc' -delete
	@echo "✅ Cleanup complete!"

status: ## Show current infrastructure state
	@if [ -f .infrastructure_state.yml ]; then \
		echo "Current infrastructure state:"; \
		cat .infrastructure_state.yml; \
	else \
		echo "No infrastructure state found. Run 'make provision' first."; \
	fi

list-instances: ## List running EC2 instances
	@echo "Listing EC2 instances..."
	aws ec2 describe-instances \
		--filters "Name=tag:ManagedBy,Values=ansible" "Name=instance-state-name,Values=running" \
		--query 'Reservations[*].Instances[*].[InstanceId,PublicIpAddress,Tags[?Key==`Name`].Value|[0],State.Name]' \
		--output table

list-vpcs: ## List VPCs managed by this project
	@echo "Listing VPCs..."
	aws ec2 describe-vpcs \
		--filters "Name=tag:ManagedBy,Values=ansible" \
		--query 'Vpcs[*].[VpcId,CidrBlock,Tags[?Key==`Name`].Value|[0]]' \
		--output table

list-albs: ## List Application Load Balancers
	@echo "Listing Application Load Balancers..."
	aws elbv2 describe-load-balancers \
		--query 'LoadBalancers[*].[LoadBalancerName,DNSName,State.Code]' \
		--output table

validate: ## Validate Ansible playbooks syntax
	@echo "Validating playbooks..."
	ansible-playbook playbooks/provision.yml --syntax-check
	ansible-playbook playbooks/deploy.yml --syntax-check
	ansible-playbook playbooks/teardown.yml --syntax-check
	@echo "✅ All playbooks are valid!"

cost-estimate: ## Show estimated costs
	@echo "💰 Estimated AWS costs (us-east-1):"
	@echo ""
	@echo "Resources:"
	@echo "  • 2x t2.micro instances:        \$$0.0232/hour = \$$0.56/day"
	@echo "  • 1x Application Load Balancer: \$$0.0225/hour = \$$0.54/day"
	@echo ""
	@echo "Total: ~\$$0.034/hour = ~\$$1.10/day = ~\$$33/month"
	@echo ""
	@echo "⚠️  Note: These are estimates. Actual costs may vary."
	@echo "⚠️  Free tier: 750 hours/month for first 12 months"
	@echo ""
	@echo "💡 Always run 'make teardown' when done to avoid charges!"
