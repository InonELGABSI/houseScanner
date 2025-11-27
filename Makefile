# =============================================================================
# HouseScanner Unified Makefile
# =============================================================================
# One Makefile for all environments: dev (minikube) and prod (AWS EKS)
#
# Quick Start:
#   Dev Setup:  make dev-setup         # Complete local development setup
#   Dev Update: make dev-update        # Update dev after code changes (stops ports, rebuilds, restarts ports)
#   Prod:       make prod-all          # Complete production deployment to AWS
#
# Prerequisites:
#   Dev:  Docker Desktop/Minikube, kubectl, Helm 3.x
#   Prod: AWS CLI configured, Terraform, kubectl, Helm 3.x, Docker Hub account

# =============================================================================
# Configuration
# =============================================================================

# Default environment
ENV ?= dev

# Minikube configuration
MINIKUBE_PROFILE ?= housescanner-dev
MINIKUBE_MEMORY ?= 8192
MINIKUBE_CPUS ?= 4
MINIKUBE_DRIVER ?= docker

# Kubernetes configuration
NAMESPACE = housescanner-$(ENV)
RELEASE_NAME = housescanner
CHART_PATH = ./k8s/helm/housescanner
VALUES_FILE = ./k8s/environments/$(ENV).yaml

# Colors
GREEN = \033[0;32m
YELLOW = \033[1;33m
RED = \033[0;31m
NC = \033[0m

# =============================================================================
# Help
# =============================================================================

.PHONY: help
help:
	@echo "$(GREEN)═══════════════════════════════════════════════════════════$(NC)"
	@echo "$(GREEN)  HouseScanner Unified Deployment System$(NC)"
	@echo "$(GREEN)═══════════════════════════════════════════════════════════$(NC)"
	@echo ""
	@echo "$(YELLOW)PRODUCTION (AWS EKS):$(NC)"
	@echo "  $(GREEN)prod-validate$(NC)        Validate prerequisites before deployment"
	@echo "  $(GREEN)prod-all$(NC)              Complete production deployment (one command!)"
	@echo "  $(GREEN)prod-infra$(NC)            Provision AWS infrastructure (Terraform)"
	@echo "  $(GREEN)prod-configure-kubectl$(NC) Configure kubectl for EKS"
	@echo "  $(GREEN)prod-apply-outputs$(NC)   Apply Terraform outputs to prod.yaml"
	@echo "  $(GREEN)prod-load-db$(NC)         Load database schema to RDS"
	@echo "  $(GREEN)prod-install-alb$(NC)     Install AWS Load Balancer Controller"
	@echo "  $(GREEN)prod-build$(NC)           Build and push Docker images to registry"
	@echo "  $(GREEN)prod-deploy$(NC)          Deploy application to EKS"
	@echo "  $(GREEN)prod-verify$(NC)          Verify deployment and show LoadBalancer URL"
	@echo "  $(GREEN)prod-status$(NC)          Show production status"
	@echo "  $(GREEN)prod-logs$(NC)            Tail production logs"
	@echo "  $(GREEN)prod-update-urls$(NC)     Update LoadBalancer URLs in prod.yaml"
	@echo "  $(GREEN)prod-rebuild-client$(NC)  Rebuild client with current backend URL"
	@echo "  $(GREEN)prod-clean$(NC)           Uninstall production deployment"
	@echo "  $(GREEN)prod-redeploy$(NC)        Clean, deploy, update URLs, rebuild client"
	@echo "  $(GREEN)prod-infra-destroy$(NC)   Destroy all AWS infrastructure"
	@echo ""
	@echo "$(YELLOW)DEVELOPMENT (Minikube):$(NC)"
	@echo "  $(GREEN)dev-setup$(NC)            Complete local development setup"
	@echo "  $(GREEN)dev-build$(NC)            Build Docker images for minikube (uses localhost URLs)"
	@echo "  $(GREEN)dev-deploy$(NC)           Deploy to minikube"
	@echo "  $(GREEN)dev-upgrade$(NC)          Rebuild and redeploy"
	@echo "  $(GREEN)dev-update$(NC)           Stop ports, rebuild, deploy, restart ports (one command!)"
	@echo "  $(GREEN)dev-update-service$(NC)   Update single service (service=client-pwa|backend|agents-service)"
	@echo "  $(GREEN)dev-restart$(NC)          Restart all pods"
	@echo "  $(GREEN)dev-logs$(NC)             View application logs"
	@echo "  $(GREEN)dev-ports$(NC)            Start port-forwarding (localhost:3001)"
	@echo "  $(GREEN)dev-ports-stop$(NC)       Stop port-forwarding"
	@echo "  $(GREEN)dev-ports-status$(NC)     Check port-forwarding status"
	@echo "  $(GREEN)dev-shell$(NC)            Shell into pod (service=backend|postgres|redis)"
	@echo "  $(GREEN)dev-status$(NC)           Show development status"
	@echo "  $(GREEN)dev-clean$(NC)            Clean development environment"
	@echo "  $(GREEN)dev-clean-all$(NC)        Stop everything including minikube"
	@echo "  $(GREEN)dev-nuke$(NC)             Delete minikube cluster completely"
	@echo ""
	@echo "$(YELLOW)MINIKUBE:$(NC)"
	@echo "  $(GREEN)minikube-start$(NC)       Start minikube cluster"
	@echo "  $(GREEN)minikube-stop$(NC)        Stop minikube cluster"
	@echo "  $(GREEN)minikube-delete$(NC)      Delete minikube cluster"
	@echo ""
	@echo "$(YELLOW)MONITORING:$(NC)"
	@echo "  $(GREEN)monitoring-install$(NC)   Install Prometheus + Grafana (env=dev|prod)"
	@echo "  $(GREEN)monitoring-uninstall$(NC) Uninstall monitoring stack (env=dev|prod)"
	@echo "  $(GREEN)monitoring-grafana$(NC)   Access Grafana dashboard (env=dev|prod)"
	@echo ""
	@echo "$(YELLOW)DATABASE:$(NC)"
	@echo "  $(GREEN)db-migrate$(NC)           Run database migrations"
	@echo "  $(GREEN)db-shell$(NC)             Open PostgreSQL shell"
	@echo "  $(GREEN)redis-cli$(NC)            Open Redis CLI"
	@echo "  $(GREEN)minio-console$(NC)        Show MinIO credentials"
	@echo ""
	@echo "$(YELLOW)UTILITIES:$(NC)"
	@echo "  $(GREEN)status$(NC)               Show cluster status"
	@echo "  $(GREEN)helm-template$(NC)        Render Helm templates"
	@echo "  $(GREEN)helm-lint$(NC)            Lint Helm chart"
	@echo "  $(GREEN)clean-images$(NC)         Clean up Docker images"
	@echo ""
	@echo "$(YELLOW)Examples:$(NC)"
	@echo "  make prod-all                      # Full prod deployment"
	@echo "  make dev-setup                     # Full dev setup"
	@echo "  make prod-build prod-deploy        # Update production"
	@echo "  make dev-logs service=backend      # View backend logs"

# =============================================================================
# Production Automation (AWS EKS)
# =============================================================================

.PHONY: prod-all prod-validate prod-infra prod-infra-destroy prod-configure-kubectl prod-apply-outputs prod-load-db prod-install-alb prod-build prod-deploy prod-verify prod-status prod-logs

# Validate prerequisites before deployment
prod-validate:
	@echo "$(YELLOW)🔍 Validating production prerequisites...$(NC)"
	@./scripts/k8s/validate-prod-prerequisites.sh

prod-all: prod-validate prod-infra prod-configure-kubectl prod-apply-outputs prod-load-db prod-install-alb prod-build prod-deploy monitoring-install-prod prod-verify
	@echo ""
	@echo "$(GREEN)🎉 Production deployment complete!$(NC)"
	@echo ""
	@echo "$(YELLOW)Access your application at:$(NC)"
	@kubectl get ingress -n housescanner-prod -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}' | xargs -I {} echo "  http://{}"
	@echo ""
	@echo "$(YELLOW)Monitoring:$(NC)"
	@echo "  Grafana: http://localhost:3000 (run: make monitoring-grafana env=prod)"
	@echo "  Credentials: admin/admin123"
	@echo ""
	@echo "$(YELLOW)Useful commands:$(NC)"
	@echo "  make prod-status    # Check status"
	@echo "  make prod-logs      # View logs"
	@echo ""

prod-infra:
	@echo "$(YELLOW)🏗️  Provisioning AWS infrastructure (Terraform)...$(NC)"
	@cd k8s/terraform/environments/prod && terraform init
	@if [ -f secrets.tfvars ]; then \
		cd k8s/terraform/environments/prod && terraform apply -var-file="secrets.tfvars" -auto-approve; \
	else \
		echo "$(RED)⚠️  secrets.tfvars not found. Create it with db_master_password$(NC)"; \
		exit 1; \
	fi
		@echo "$(GREEN)✅ Infrastructure provisioned!$(NC)"

prod-infra-destroy:
	@echo "$(RED)💥 Destroying AWS infrastructure...$(NC)"
	@read -p "Are you sure? Type 'yes' to confirm: " confirm; \
	if [ "$$confirm" = "yes" ]; then \
		echo "$(YELLOW)🧹 Step 1: Cleaning up Kubernetes-created resources...$(NC)"; \
		./scripts/k8s/cleanup-k8s-resources.sh housescanner-prod $$(cd k8s/terraform/environments/prod && terraform output -raw vpc_id 2>/dev/null || echo "") || true; \
		echo "$(YELLOW)🧰 Step 2: Emptying S3 bucket (including all versions)...$(NC)"; \
		BUCKET=$$(cd k8s/terraform/environments/prod && terraform output -raw storage_bucket 2>/dev/null || echo ""); \
		if [ -n "$$BUCKET" ]; then \
			./scripts/k8s/empty-s3-bucket.sh "$$BUCKET" || true; \
		else \
			echo "$(YELLOW)No Terraform output storage_bucket found - skipping S3 cleanup$(NC)"; \
		fi; \
		echo "$(YELLOW)☁️  Step 3: Deleting ElastiCache cluster...$(NC)"; \
		REDIS_GROUP=$$(aws elasticache describe-replication-groups --region eu-central-1 --query 'ReplicationGroups[?contains(ReplicationGroupId, `housescanner-prod`)].ReplicationGroupId' --output text 2>/dev/null || echo ""); \
		if [ -n "$$REDIS_GROUP" ]; then \
			echo "Deleting ElastiCache: $$REDIS_GROUP"; \
			aws elasticache delete-replication-group --replication-group-id "$$REDIS_GROUP" --region eu-central-1 2>/dev/null || echo "Already deleted"; \
			echo "Waiting 90s for ElastiCache to start deleting..."; \
			sleep 90; \
		else \
			echo "No ElastiCache cluster found"; \
		fi; \
		echo "$(YELLOW)🔥 Step 4: Running initial Terraform destroy...$(NC)"; \
		cd k8s/terraform/environments/prod && terraform destroy -auto-approve || true; \
		echo "$(YELLOW)⏳ Step 5: Waiting for EKS node groups to finish deleting...$(NC)"; \
		while true; do \
			NODE_GROUPS=$$(aws eks list-nodegroups --cluster-name housescanner-prod --region eu-central-1 --query 'nodegroups' --output text 2>/dev/null || echo ""); \
			if [ -z "$$NODE_GROUPS" ]; then \
				echo "$(GREEN)✅ All node groups deleted$(NC)"; \
				break; \
			fi; \
			echo "Node groups still deleting: $$NODE_GROUPS"; \
			sleep 30; \
		done; \
		echo "$(YELLOW)🗑️  Step 6: Deleting EKS cluster...$(NC)"; \
		aws eks delete-cluster --name housescanner-prod --region eu-central-1 2>/dev/null || echo "Cluster already deleted"; \
		echo "Waiting for cluster deletion to complete..."; \
		aws eks wait cluster-deleted --name housescanner-prod --region eu-central-1 2>/dev/null || echo "Cluster deleted"; \
		echo "$(YELLOW)🔥 Step 7: Running second Terraform destroy...$(NC)"; \
		cd k8s/terraform/environments/prod && terraform destroy -auto-approve || true; \
		echo "$(YELLOW)🛡️  Step 8: Cleaning up remaining security groups...$(NC)"; \
		VPC_ID=$$(aws ec2 describe-vpcs --region eu-central-1 --filters "Name=tag:Project,Values=HouseScanner" --query 'Vpcs[0].VpcId' --output text 2>/dev/null || echo ""); \
		if [ -n "$$VPC_ID" ] && [ "$$VPC_ID" != "None" ]; then \
			echo "Found VPC: $$VPC_ID"; \
			K8S_SGS=$$(aws ec2 describe-security-groups --region eu-central-1 --filters "Name=vpc-id,Values=$$VPC_ID" "Name=group-name,Values=k8s-traffic-*" --query 'SecurityGroups[].GroupId' --output text 2>/dev/null || echo ""); \
			if [ -n "$$K8S_SGS" ]; then \
				echo "Deleting Kubernetes-created security groups: $$K8S_SGS"; \
				for SG in $$K8S_SGS; do \
					echo "Deleting security group: $$SG"; \
					aws ec2 delete-security-group --group-id "$$SG" --region eu-central-1 2>/dev/null || echo "Failed to delete $$SG"; \
				done; \
			else \
				echo "No k8s-traffic security groups found"; \
			fi; \
		else \
			echo "No VPC found - skipping security group cleanup"; \
		fi; \
		echo "$(YELLOW)🔥 Step 9: Final Terraform destroy for VPC cleanup...$(NC)"; \
		cd k8s/terraform/environments/prod && terraform destroy -auto-approve; \
		echo "$(GREEN)✅ Infrastructure destroyed!$(NC)"; \
		echo "$(CYAN)📊 Verify cleanup with: make prod-verify-cleanup$(NC)"; \
	else \
		echo "$(YELLOW)Cancelled.$(NC)"; \
	fi

prod-configure-kubectl:
	@echo "$(YELLOW)⚙️  Configuring kubectl for EKS...$(NC)"
	@aws eks update-kubeconfig --region eu-central-1 --name housescanner-prod
	@kubectl get nodes
	@echo "$(GREEN)✅ kubectl configured!$(NC)"

prod-verify-cleanup:
	@echo "$(CYAN)🔍 Verifying AWS resources cleanup...$(NC)"
	@echo "\n$(YELLOW)=== EKS Clusters ===$(NC)"
	@aws eks list-clusters --region eu-central-1 --output table || echo "Error checking EKS"
	@echo "\n$(YELLOW)=== RDS Instances ===$(NC)"
	@aws rds describe-db-instances --region eu-central-1 --query 'DBInstances[].DBInstanceIdentifier' --output table || echo "Error checking RDS"
	@echo "\n$(YELLOW)=== ElastiCache Clusters ===$(NC)"
	@aws elasticache describe-replication-groups --region eu-central-1 --query 'ReplicationGroups[].ReplicationGroupId' --output table || echo "Error checking ElastiCache"
	@echo "\n$(YELLOW)=== S3 Buckets (housescanner) ===$(NC)"
	@aws s3 ls | grep housescanner || echo "$(GREEN)✅ No housescanner buckets found$(NC)"
	@echo "\n$(YELLOW)=== VPCs (HouseScanner) ===$(NC)"
	@aws ec2 describe-vpcs --region eu-central-1 --filters "Name=tag:Project,Values=HouseScanner" --query 'Vpcs[].VpcId' --output table || echo "Error checking VPCs"
	@echo "\n$(GREEN)✅ Verification complete!$(NC)"

prod-apply-outputs:
	@echo "$(YELLOW)📝 Applying Terraform outputs to prod.yaml...$(NC)"
	@./scripts/k8s/apply-terraform-outputs.sh
	@echo "$(GREEN)✅ Outputs applied!$(NC)"

prod-load-db:
	@echo "$(YELLOW)💾 Loading database schema to RDS...$(NC)"
	@./scripts/k8s/load-prod-database.sh
	@echo "$(GREEN)✅ Database loaded!$(NC)"

prod-install-alb:
	@echo "$(YELLOW)🔧 Installing AWS Load Balancer Controller...$(NC)"
	@helm repo add eks https://aws.github.io/eks-charts 2>/dev/null || true
	@helm repo update
	@helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
		-n kube-system \
		--set clusterName=housescanner-prod \
		--set serviceAccount.create=true \
		--set serviceAccount.name=aws-load-balancer-controller \
		2>/dev/null || echo "$(YELLOW)ALB Controller already installed$(NC)"
	@echo "$(GREEN)✅ ALB Controller ready!$(NC)"

prod-build:
	@echo "$(YELLOW)🔨 Building production Docker images...$(NC)"
	@./scripts/k8s/build-images.sh prod
	@echo "$(GREEN)✅ Images built and pushed!$(NC)"

prod-deploy:
	@echo "$(YELLOW)🚀 Deploying to production...$(NC)"
	@./scripts/k8s/deploy.sh prod
	@echo "$(GREEN)✅ Deployed to production!$(NC)"

prod-verify:
	@echo "$(YELLOW)🔍 Verifying production deployment...$(NC)"
	@echo ""
	@echo "$(GREEN)Pods:$(NC)"
	@kubectl get pods -n housescanner-prod
	@echo ""
	@echo "$(GREEN)Services:$(NC)"
	@kubectl get services -n housescanner-prod
	@echo ""
	@echo "$(GREEN)Ingress:$(NC)"
	@kubectl get ingress -n housescanner-prod
	@echo ""
	@echo "$(GREEN)LoadBalancer URL:$(NC)"
	@kubectl get ingress -n housescanner-prod -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}' | xargs -I {} echo "  http://{}"
	@echo ""

prod-status:
	@echo "$(YELLOW)📊 Production status:$(NC)"
	@echo ""
	@kubectl get namespace housescanner-prod 2>/dev/null && \
		kubectl get pods,services,ingress -n housescanner-prod || \
		echo "$(RED)Production environment not found$(NC)"

prod-logs:
	@echo "$(YELLOW)📋 Tailing production logs...$(NC)"
	@kubectl logs -n housescanner-prod -l app.kubernetes.io/component=backend --tail=50 -f

prod-update-urls:
	@echo "$(YELLOW)🔄 Updating LoadBalancer URLs in prod.yaml...$(NC)"
	@CLIENT_URL=$$(kubectl get svc -n housescanner-prod housescanner-client-pwa-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""); \
	BACKEND_URL=$$(kubectl get svc -n housescanner-prod housescanner-backend-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""); \
	AGENTS_URL=$$(kubectl get svc -n housescanner-prod housescanner-agents-service-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""); \
	if [ -n "$$CLIENT_URL" ] && [ -n "$$BACKEND_URL" ] && [ -n "$$AGENTS_URL" ]; then \
		echo "$(GREEN)Found LoadBalancer URLs:$(NC)"; \
		echo "  Client:  http://$$CLIENT_URL"; \
		echo "  Backend: http://$$BACKEND_URL:3000"; \
		echo "  Agents:  http://$$AGENTS_URL:8000"; \
		sed -i.bak "s|PUBLIC_BASE_URL:.*|PUBLIC_BASE_URL: \"http://$$CLIENT_URL\"|g" k8s/environments/prod.yaml; \
		sed -i.bak "s|PUBLIC_API_URL:.*|PUBLIC_API_URL: \"http://$$BACKEND_URL:3000\"|g" k8s/environments/prod.yaml; \
		sed -i.bak "s|PUBLIC_AGENTS_URL:.*|PUBLIC_AGENTS_URL: \"http://$$AGENTS_URL:8000\"|g" k8s/environments/prod.yaml; \
		sed -i.bak "s|CORS_ORIGINS:.*|CORS_ORIGINS: '[\"http://$$CLIENT_URL\"]'|g" k8s/environments/prod.yaml; \
		rm -f k8s/environments/prod.yaml.bak; \
		echo "$(GREEN)✅ URLs updated in prod.yaml$(NC)"; \
		echo "$(YELLOW)🔄 Applying CORS configuration via Helm...$(NC)"; \
		helm upgrade housescanner k8s/helm/housescanner -n housescanner-prod \
			-f k8s/environments/prod.yaml -f k8s/environments/prod.secrets.yaml \
			--set environment=prod --wait; \
		echo "$(GREEN)✅ CORS configuration applied$(NC)"; \
	else \
		echo "$(YELLOW)⚠️  LoadBalancers not ready yet, skipping URL update$(NC)"; \
	fi

prod-rebuild-client:
	@echo "$(YELLOW)🔨 Rebuilding client with updated URLs...$(NC)"
	@BACKEND_URL=$$(kubectl get svc -n housescanner-prod housescanner-backend-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo ""); \
	if [ -n "$$BACKEND_URL" ]; then \
		cd client-pwa && \
		docker build -f Dockerfile.prod \
			--build-arg VITE_API_BASE_URL="http://$$BACKEND_URL:3000/api/v1" \
			--build-arg VITE_WS_URL="http://$$BACKEND_URL:3000" \
			-t docker.io/inon11221/housescanner-client-pwa:fae4a70-prod7 . && \
		docker push docker.io/inon11221/housescanner-client-pwa:fae4a70-prod7 && \
		echo "$(GREEN)✅ Client rebuilt with tag fae4a70-prod7$(NC)"; \
		sed -i.bak 's|tag: "fae4a70-prod.*"|tag: "fae4a70-prod7"|g' ../k8s/environments/prod.yaml; \
		rm -f ../k8s/environments/prod.yaml.bak; \
		echo "$(YELLOW)🔄 Updating client deployment...$(NC)"; \
		kubectl set image deployment/housescanner-client-pwa client-pwa=docker.io/inon11221/housescanner-client-pwa:fae4a70-prod7 -n housescanner-prod; \
		kubectl rollout status deployment/housescanner-client-pwa -n housescanner-prod --timeout=300s; \
		echo "$(GREEN)✅ Client deployment updated$(NC)"; \
	else \
		echo "$(RED)❌ Backend URL not found$(NC)"; \
		exit 1; \
	fi

prod-clean:
	@echo "$(YELLOW)🧹 Cleaning production deployment...$(NC)"
	@helm uninstall housescanner -n housescanner-prod 2>/dev/null || echo "No release to uninstall"
	@echo "$(YELLOW)⏳ Waiting for AWS LoadBalancer cleanup (60s)...$(NC)"
	@sleep 60
	@echo "$(GREEN)✅ Production deployment cleaned!$(NC)"

prod-redeploy: prod-clean prod-deploy prod-update-urls prod-rebuild-client prod-deploy
	@echo "$(GREEN)✅ Production redeployed with updated URLs!$(NC)"

# =============================================================================
# Development Environment (Minikube)
# =============================================================================

.PHONY: dev-setup dev-build dev-deploy dev-upgrade dev-update dev-update-service dev-restart dev-logs dev-ports dev-shell dev-status dev-clean dev-clean-all dev-nuke

dev-setup: minikube-start dev-build dev-deploy monitoring-install-dev
	@echo ""
	@echo "$(GREEN)🎉 Development environment is ready!$(NC)"
	@echo ""
	@echo "$(YELLOW)Access your application (choose one method):$(NC)"
	@echo ""
	@echo "$(BLUE)Option 1 - Port Forwarding (Recommended - Easy Setup):$(NC)"
	@echo "  1. Run: make dev-ports"
	@echo "  2. Visit: http://localhost:3001"
	@echo "  3. Ports: Frontend (3001), Backend (3000), Agents (8000)"
	@echo "  4. Monitoring: Grafana (3002), Prometheus (9090)"
	@echo ""
	@echo "$(BLUE)Option 2 - Ingress with /etc/hosts:$(NC)"
	@echo "  1. Get minikube IP: minikube ip -p housescanner-dev"
	@echo "  2. Add to /etc/hosts (replace <IP> with actual IP):"
	@echo "     sudo sh -c 'echo \"<IP> housescanner.dev.local api.housescanner.dev.local\" >> /etc/hosts'"
	@echo "  3. Visit: http://housescanner.dev.local"
	@echo ""
	@echo "$(BLUE)Option 3 - Minikube Tunnel:$(NC)"
	@echo "  1. Run: sudo minikube tunnel -p housescanner-dev"
	@echo "  2. Visit: http://housescanner.dev.local"
	@echo ""
	@echo "$(YELLOW)Useful commands:$(NC)"
	@echo "  make dev-ports              # Start port forwarding"
	@echo "  make dev-ports-status       # Check port forwarding"
	@echo "  make dev-logs               # View logs"
	@echo "  make dev-status             # Check status"
	@echo ""

dev-build:
	@echo "$(GREEN)Building development images...$(NC)"
	@MINIKUBE_PROFILE=$(MINIKUBE_PROFILE) ./scripts/k8s/build-images.sh dev

dev-deploy:
	@echo "$(GREEN)Deploying to development environment...$(NC)"
	@./scripts/k8s/deploy.sh dev

dev-upgrade: dev-build dev-deploy
	@echo "$(GREEN)✅ Development environment upgraded!$(NC)"

dev-update:
	@echo "$(YELLOW)🔄 Updating development environment...$(NC)"
	@echo "$(YELLOW)Step 1/5: Stopping port forwarding...$(NC)"
	@./scripts/k8s/port-forward.sh dev stop || true
	@echo ""
	@echo "$(YELLOW)Step 2/5: Building Docker images...$(NC)"
	@MINIKUBE_PROFILE=$(MINIKUBE_PROFILE) ./scripts/k8s/build-images.sh dev
	@echo ""
	@echo "$(YELLOW)Step 3/5: Deploying to minikube...$(NC)"
	@./scripts/k8s/deploy.sh dev
	@echo ""
	@echo "$(YELLOW)Step 4/5: Waiting for pods to be ready...$(NC)"
	@kubectl rollout status deployment -n $(NAMESPACE) --timeout=300s
	@echo ""
	@echo "$(YELLOW)Step 5/5: Restarting port forwarding...$(NC)"
	@sleep 3
	@./scripts/k8s/port-forward.sh dev start
	@echo ""
	@echo "$(GREEN)✅ Development environment updated and ready!$(NC)"
	@echo "$(BLUE)💡 Access the app at: http://localhost:3001$(NC)"

dev-update-service:
	@if [ -z "$(service)" ]; then \
		echo "$(RED)❌ Error: service parameter required$(NC)"; \
		echo "$(YELLOW)Usage: make dev-update-service service=<client-pwa|backend|agents-service>$(NC)"; \
		echo "$(YELLOW)Example: make dev-update-service service=client-pwa$(NC)"; \
		exit 1; \
	fi
	@if [ "$(service)" != "client-pwa" ] && [ "$(service)" != "backend" ] && [ "$(service)" != "agents-service" ]; then \
		echo "$(RED)❌ Error: Invalid service '$(service)'$(NC)"; \
		echo "$(YELLOW)Valid services: client-pwa, backend, agents-service$(NC)"; \
		exit 1; \
	fi
	@echo "$(YELLOW)🔄 Updating $(service) service only...$(NC)"
	@echo "$(YELLOW)Step 1/5: Stopping port forwarding...$(NC)"
	@./scripts/k8s/port-forward.sh dev stop || true
	@echo ""
	@echo "$(YELLOW)Step 2/5: Building $(service) image...$(NC)"
	@eval "$$(minikube docker-env -p $(MINIKUBE_PROFILE))" && \
		cd $(service) && \
		docker build -t housescanner-$(service):dev -f Dockerfile.prod . && \
		cd ..
	@echo ""
	@echo "$(YELLOW)Step 3/5: Restarting $(service) deployment...$(NC)"
	@kubectl rollout restart deployment/housescanner-$(service) -n $(NAMESPACE)
	@echo ""
	@echo "$(YELLOW)Step 4/5: Waiting for $(service) to be ready...$(NC)"
	@kubectl rollout status deployment/housescanner-$(service) -n $(NAMESPACE) --timeout=300s
	@echo ""
	@echo "$(YELLOW)Step 5/5: Restarting port forwarding...$(NC)"
	@sleep 3
	@./scripts/k8s/port-forward.sh dev start
	@echo ""
	@echo "$(GREEN)✅ $(service) updated and ready!$(NC)"
	@echo "$(BLUE)💡 Access the app at: http://localhost:3001$(NC)"

dev-restart:
	@echo "$(GREEN)Restarting application pods...$(NC)"
	@kubectl rollout restart deployment -n $(NAMESPACE)
	@kubectl rollout status deployment -n $(NAMESPACE) --timeout=300s

dev-logs:
	@./scripts/k8s/logs.sh dev

dev-ports:
	@echo "$(GREEN)Starting port-forwarding...$(NC)"
	@./scripts/k8s/port-forward.sh dev start

dev-ports-stop:
	@echo "$(YELLOW)Stopping port-forwarding...$(NC)"
	@./scripts/k8s/port-forward.sh dev stop

dev-ports-status:
	@./scripts/k8s/port-forward.sh dev status

dev-shell:
	@if [ -z "$(service)" ]; then \
		echo "$(RED)Usage: make dev-shell service=<backend|postgres|redis|minio>$(NC)"; \
		exit 1; \
	fi
	@echo "$(GREEN)Opening shell in $(service) pod...$(NC)"
	@kubectl exec -it -n $(NAMESPACE) $$(kubectl get pods -n $(NAMESPACE) -l app.kubernetes.io/component=$(service) -o jsonpath='{.items[0].metadata.name}') -- /bin/bash || \
	 kubectl exec -it -n $(NAMESPACE) $$(kubectl get pods -n $(NAMESPACE) -l app.kubernetes.io/component=$(service) -o jsonpath='{.items[0].metadata.name}') -- /bin/sh

dev-status:
	@echo "$(GREEN)Development Status:$(NC)"
	@echo ""
	@kubectl cluster-info 2>/dev/null || echo "$(RED)Cluster not running$(NC)"
	@echo ""
	@helm list -n $(NAMESPACE) 2>/dev/null || echo "$(RED)No releases found$(NC)"
	@echo ""
	@kubectl get pods -n $(NAMESPACE) 2>/dev/null || echo "$(RED)Namespace not found$(NC)"

dev-clean:
	@echo "$(YELLOW)Cleaning up development environment...$(NC)"
	@./scripts/k8s/cleanup.sh app

dev-clean-all: dev-clean
	@echo "$(YELLOW)Stopping minikube...$(NC)"
	@minikube stop -p $(MINIKUBE_PROFILE)
	@echo "$(GREEN)✅ Development environment cleaned!$(NC)"

dev-nuke:
	@echo "$(RED)⚠️  WARNING: This will delete EVERYTHING!$(NC)"
	@read -p "Type 'nuke' to confirm: " confirm; \
	if [ "$$confirm" = "nuke" ]; then \
		./scripts/k8s/cleanup.sh nuclear; \
		echo "$(GREEN)✅ Nuked!$(NC)"; \
	else \
		echo "$(YELLOW)Cancelled.$(NC)"; \
	fi

# =============================================================================
# Minikube Management
# =============================================================================

.PHONY: minikube-start minikube-stop minikube-delete

minikube-start:
	@echo "$(GREEN)Starting minikube...$(NC)"
	@./scripts/k8s/minikube-start.sh

minikube-stop:
	@echo "$(YELLOW)Stopping minikube...$(NC)"
	@minikube stop -p $(MINIKUBE_PROFILE)

minikube-delete:
	@echo "$(RED)Deleting minikube cluster...$(NC)"
	@minikube delete -p $(MINIKUBE_PROFILE)

# =============================================================================
# Database & Storage
# =============================================================================

.PHONY: db-migrate db-shell redis-cli minio-console

db-migrate:
	@echo "$(GREEN)Running database migrations...$(NC)"
	@kubectl create job -n $(NAMESPACE) manual-migrate-$$(date +%s) \
		--from=job/$(RELEASE_NAME)-prisma-migrate \
		--dry-run=client -o yaml | kubectl apply -f -

db-shell:
	@echo "$(GREEN)Opening PostgreSQL shell...$(NC)"
	@kubectl exec -it -n $(NAMESPACE) $$(kubectl get pods -n $(NAMESPACE) -l app.kubernetes.io/component=postgres -o jsonpath='{.items[0].metadata.name}') \
		-- psql -U housescanner -d housescanner_dev

redis-cli:
	@echo "$(GREEN)Opening Redis CLI...$(NC)"
	@kubectl exec -it -n $(NAMESPACE) $$(kubectl get pods -n $(NAMESPACE) -l app.kubernetes.io/component=redis -o jsonpath='{.items[0].metadata.name}') \
		-- redis-cli

minio-console:
	@echo "$(GREEN)MinIO Console Access:$(NC)"
	@echo "URL: http://minio.housescanner.dev.local"
	@echo "Username: $$(kubectl get secret -n $(NAMESPACE) $(RELEASE_NAME)-minio-admin -o jsonpath='{.data.MINIO_ROOT_USER}' | base64 -d)"
	@echo "Password: $$(kubectl get secret -n $(NAMESPACE) $(RELEASE_NAME)-minio-admin -o jsonpath='{.data.MINIO_ROOT_PASSWORD}' | base64 -d)"

# =============================================================================
# Monitoring (Prometheus + Grafana)
# =============================================================================

.PHONY: monitoring-install monitoring-install-dev monitoring-install-prod monitoring-uninstall monitoring-grafana

monitoring-install-dev:
	@echo "$(GREEN)Installing monitoring stack for development...$(NC)"
	@./scripts/k8s/install-monitoring.sh dev

monitoring-install-prod:
	@echo "$(GREEN)📊 Installing monitoring stack for production...$(NC)"
	@./scripts/k8s/install-monitoring.sh prod
	@echo "$(GREEN)✅ Monitoring installed! Access Grafana with: make monitoring-grafana env=prod$(NC)"

monitoring-install:
	@if [ -z "$(env)" ]; then \
		echo "$(RED)Error: Please specify env=dev or env=prod$(NC)"; \
		echo "Example: make monitoring-install env=dev"; \
		exit 1; \
	fi
	@./scripts/k8s/install-monitoring.sh $(env)

monitoring-uninstall:
	@if [ -z "$(env)" ]; then \
		echo "$(RED)Error: Please specify env=dev or env=prod$(NC)"; \
		echo "Example: make monitoring-uninstall env=dev"; \
		exit 1; \
	fi
	@echo "$(YELLOW)Uninstalling monitoring stack from $(env) environment...$(NC)"
	@helm uninstall monitoring -n monitoring-$(env) || echo "$(YELLOW)Monitoring stack not found$(NC)"
	@kubectl delete namespace monitoring-$(env) || echo "$(YELLOW)Namespace not found$(NC)"
	@echo "$(GREEN)✅ Monitoring stack uninstalled$(NC)"

monitoring-grafana:
	@if [ -z "$(env)" ]; then \
		echo "$(RED)Error: Please specify env=dev or env=prod$(NC)"; \
		echo "Example: make monitoring-grafana env=dev"; \
		exit 1; \
	fi
	@if [ "$(env)" = "dev" ]; then \
		echo "$(GREEN)Starting port-forward to Grafana...$(NC)"; \
		echo "$(YELLOW)Access Grafana at: http://localhost:3002$(NC)"; \
		echo "$(YELLOW)Username: admin$(NC)"; \
		echo "$(YELLOW)Password: admin123$(NC)"; \
		echo ""; \
		kubectl port-forward -n monitoring-dev svc/monitoring-grafana 3002:80; \
	else \
		echo "$(GREEN)Getting Grafana LoadBalancer URL...$(NC)"; \
		kubectl get svc -n monitoring-prod monitoring-grafana; \
		echo ""; \
		echo "$(YELLOW)Username: admin$(NC)"; \
		echo "$(YELLOW)Password: admin123$(NC)"; \
	fi

# =============================================================================
# Utilities
# =============================================================================

.PHONY: status helm-template helm-lint clean-images

status:
	@echo "$(GREEN)Cluster Status:$(NC)"
	@kubectl cluster-info
	@echo ""
	@kubectl get nodes

helm-template:
	@helm template $(RELEASE_NAME) $(CHART_PATH) \
		-f $(VALUES_FILE) \
		--namespace $(NAMESPACE)

helm-lint:
	@echo "$(GREEN)Linting Helm chart...$(NC)"
	@helm lint $(CHART_PATH)

clean-images:
	@echo "$(YELLOW)Cleaning up Docker images...$(NC)"
	@docker system prune -f
	@docker image prune -f

# Default target
.DEFAULT_GOAL := help
