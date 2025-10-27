# Makefile for Server Sorcery 101 - Kubernetes Edition
# For WSL (Windows Subsystem for Linux) and Linux

.PHONY: help all build deploy deploy-monitoring status logs clean test

# Variables
NAMESPACE := server-sorcery
MONITORING_NS := monitoring
IMAGE_APP := localhost:5000/app-server:latest
IMAGE_WEB := localhost:5000/web-server:latest

# Use bash shell
SHELL := /bin/bash
.SHELLFLAGS := -c

help: ## Show this help message
	@echo "Server Sorcery 101 - Kubernetes Management Commands"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Available targets:"
	@echo "  help              - Show this help message"
	@echo "  all               - Build and deploy everything"
	@echo "  build             - Build Docker images"
	@echo "  deploy            - Deploy application to Kubernetes"
	@echo "  deploy-monitoring - Deploy Prometheus and Grafana"
	@echo "  deploy-all        - Deploy application and monitoring"
	@echo "  status            - Show deployment status"
	@echo "  logs              - View application logs"
	@echo "  logs-app          - View app-server logs"
	@echo "  logs-web          - View web-server logs"
	@echo "  test              - Run connectivity tests"
	@echo "  scale-web         - Scale web servers (REPLICAS=3)"
	@echo "  restart-app       - Restart app server"
	@echo "  restart-web       - Restart web servers"
	@echo "  shell-app         - Open shell in app server"
	@echo "  shell-web         - Open shell in web server"
	@echo "  port-forward      - Create port forwarding"
	@echo "  port-forward-monitoring - Forward Prometheus and Grafana ports"
	@echo "  get-url           - Get application URL"
	@echo "  install-ingress   - Install NGINX Ingress Controller"
	@echo "  clean             - Delete all resources"
	@echo "  clean-all         - Delete everything including monitoring"
	@echo ""

all: build deploy ## Build images and deploy everything
	@echo "✓ Deployment complete!"

build: ## Build Docker images
	@echo "Building Docker images..."
	docker build -t $(IMAGE_APP) -f Dockerfile.app .
	docker build -t $(IMAGE_WEB) -f Dockerfile.web .
	@echo "✓ Images built successfully"

deploy: ## Deploy application to Kubernetes
	@echo "Deploying application to Kubernetes..."
	kubectl apply -f k8s/namespace.yaml
	kubectl apply -f k8s/devops-serviceaccount.yaml
	kubectl apply -f k8s/app-deployment.yaml
	kubectl apply -f k8s/app-service.yaml
	kubectl apply -f k8s/web-deployment.yaml
	kubectl apply -f k8s/web-service.yaml
	kubectl apply -f k8s/lb-ingress.yaml
	kubectl apply -f k8s/network-policy.yaml
	@echo "Waiting for pods to be ready..."
	kubectl wait --for=condition=ready pod -l app=app-server -n $(NAMESPACE) --timeout=120s || true
	kubectl wait --for=condition=ready pod -l app=web-server -n $(NAMESPACE) --timeout=120s || true
	@echo "✓ Application deployed"

deploy-monitoring: ## Deploy Prometheus and Grafana
	@echo "Deploying monitoring stack..."
	kubectl apply -f k8s/monitoring/prometheus-deploy.yaml
	kubectl apply -f k8s/monitoring/grafana-deploy.yaml
	@echo "Waiting for monitoring pods..."
	kubectl wait --for=condition=ready pod -l app=prometheus -n $(MONITORING_NS) --timeout=120s || true
	kubectl wait --for=condition=ready pod -l app=grafana -n $(MONITORING_NS) --timeout=120s || true
	@echo "✓ Monitoring deployed"
	@echo ""
	@echo "Access Grafana:"
	@echo "  kubectl port-forward -n monitoring svc/grafana 3000:3000"
	@echo "  http://localhost:3000 (admin/admin)"

deploy-all: deploy deploy-monitoring ## Deploy application and monitoring
	@echo "✓ Full deployment complete"

status: ## Show deployment status
	@echo "=== Namespaces ==="
	@kubectl get namespaces | grep -E "NAME|$(NAMESPACE)|$(MONITORING_NS)" || true
	@echo ""
	@echo "=== Pods in $(NAMESPACE) ==="
	@kubectl get pods -n $(NAMESPACE) -o wide
	@echo ""
	@echo "=== Services in $(NAMESPACE) ==="
	@kubectl get services -n $(NAMESPACE)
	@echo ""
	@echo "=== Ingress ==="
	@kubectl get ingress -n $(NAMESPACE)
	@echo ""

logs: logs-app logs-web ## View all application logs

logs-app: ## View app-server logs
	@echo "=== App Server Logs ==="
	kubectl logs -n $(NAMESPACE) -l app=app-server --tail=50

logs-web: ## View web-server logs
	@echo "=== Web Server Logs ==="
	kubectl logs -n $(NAMESPACE) -l app=web-server --tail=50

logs-follow: ## Follow application logs
	kubectl logs -n $(NAMESPACE) -l app=app-server -f

test: ## Run connectivity tests
	@echo "Running connectivity tests..."
	@echo ""
	@echo "1. Checking pods..."
	kubectl get pods -n $(NAMESPACE)
	@echo ""
	@echo "2. Testing web server health..."
	kubectl exec -n $(NAMESPACE) deployment/web-server -- curl -s http://localhost/health
	@echo ""
	@echo "3. Testing app server connectivity from web server..."
	kubectl exec -n $(NAMESPACE) deployment/web-server -- curl -s http://app-service:8080/health
	@echo ""
	@echo "4. Testing DNS resolution..."
	kubectl exec -n $(NAMESPACE) deployment/web-server -- nslookup app-service
	@echo ""
	@echo "✓ All tests completed"

scale-web: ## Scale web servers (usage: make scale-web REPLICAS=3)
	@echo "Scaling web servers to $(REPLICAS) replicas..."
	kubectl scale deployment web-server -n $(NAMESPACE) --replicas=$(REPLICAS)
	@echo "✓ Scaled successfully"

restart-app: ## Restart app server
	@echo "Restarting app server..."
	kubectl rollout restart deployment/app-server -n $(NAMESPACE)
	kubectl rollout status deployment/app-server -n $(NAMESPACE)

restart-web: ## Restart web servers
	@echo "Restarting web servers..."
	kubectl rollout restart deployment/web-server -n $(NAMESPACE)
	kubectl rollout status deployment/web-server -n $(NAMESPACE)

shell-app: ## Open shell in app server pod
	kubectl exec -it -n $(NAMESPACE) deployment/app-server -- bash

shell-web: ## Open shell in web server pod
	kubectl exec -it -n $(NAMESPACE) deployment/web-server -- sh

port-forward: ## Create port forwarding to services
	@echo "Creating port forwarding..."
	@echo "Web Server: http://localhost:8080"
	@echo "App Server: http://localhost:8081"
	@echo ""
	@echo "Press Ctrl+C to stop"
	@kubectl port-forward -n $(NAMESPACE) svc/web-service 8080:80 & \
	kubectl port-forward -n $(NAMESPACE) svc/app-service 8081:8080

port-forward-monitoring: ## Forward Prometheus and Grafana ports
	@echo "Forwarding monitoring services..."
	@echo "Prometheus: http://localhost:9090"
	@echo "Grafana: http://localhost:3000"
	@echo ""
	@kubectl port-forward -n $(MONITORING_NS) svc/prometheus 9090:9090 & \
	kubectl port-forward -n $(MONITORING_NS) svc/grafana 3000:3000

get-url: ## Get application URL
	@echo "Application Access URLs:"
	@echo ""
	@echo "Docker Desktop:"
	@echo "  http://localhost"
	@echo ""
	@echo "Port Forward:"
	@echo "  make port-forward"
	@echo "  Then visit: http://localhost:8080"
	@echo ""

install-ingress: ## Install NGINX Ingress Controller
	@echo "Installing NGINX Ingress Controller..."
	kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.8.1/deploy/static/provider/cloud/deploy.yaml
	@echo "Waiting for ingress controller..."
	kubectl wait --namespace ingress-nginx --for=condition=ready pod --selector=app.kubernetes.io/component=controller --timeout=120s
	@echo "✓ Ingress controller installed"

describe-app: ## Describe app server deployment
	kubectl describe deployment app-server -n $(NAMESPACE)

describe-web: ## Describe web server deployment
	kubectl describe deployment web-server -n $(NAMESPACE)

get-events: ## Show recent cluster events
	@echo "Recent events in $(NAMESPACE):"
	kubectl get events -n $(NAMESPACE) --sort-by='.lastTimestamp'

top: ## Show resource usage
	@echo "=== Nodes ==="
	kubectl top nodes
	@echo ""
	@echo "=== Pods in $(NAMESPACE) ==="
	kubectl top pods -n $(NAMESPACE)

validate: ## Validate Kubernetes manifests
	@echo "Validating manifests..."
	kubectl apply --dry-run=client -f k8s/
	@echo "✓ All manifests are valid"

clean: ## Delete application resources
	@echo "Deleting application resources..."
	kubectl delete namespace $(NAMESPACE) --ignore-not-found=true
	@echo "✓ Application resources deleted"

clean-monitoring: ## Delete monitoring resources
	@echo "Deleting monitoring resources..."
	kubectl delete namespace $(MONITORING_NS) --ignore-not-found=true
	@echo "✓ Monitoring resources deleted"

clean-all: clean clean-monitoring ## Delete all resources
	@echo "✓ All resources deleted"

clean-images: ## Remove Docker images
	@echo "Removing Docker images..."
	docker rmi $(IMAGE_APP) $(IMAGE_WEB) || true
	@echo "✓ Images removed"

.DEFAULT_GOAL := help
