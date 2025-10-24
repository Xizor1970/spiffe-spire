#!/bin/bash

# Deploy Services Script
# Deploys the chat-agent and database services to Kubernetes

set -e

echo "Deploying services to Kubernetes..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Deploy database service
echo -e "\n${YELLOW}Deploying database service...${NC}"
kubectl apply -f k8s/database/deployment.yaml
echo -e "${GREEN}✓ Database service deployed${NC}"

# Wait for database to be ready
echo -e "\n${YELLOW}Waiting for database to be ready...${NC}"
kubectl wait --for=condition=ready pod -l app=database --timeout=120s
echo -e "${GREEN}✓ Database is ready${NC}"

# Deploy chat-agent service
echo -e "\n${YELLOW}Deploying chat-agent service...${NC}"
kubectl apply -f k8s/chat-agent/deployment.yaml
echo -e "${GREEN}✓ Chat-agent service deployed${NC}"

# Wait for chat-agent to be ready
echo -e "\n${YELLOW}Waiting for chat-agent to be ready...${NC}"
kubectl wait --for=condition=ready pod -l app=chat-agent --timeout=120s
echo -e "${GREEN}✓ Chat-agent is ready${NC}"

# Show service status
echo -e "\n${YELLOW}Service Status:${NC}"
kubectl get pods -l 'app in (chat-agent,database)'
kubectl get svc -l 'app in (chat-agent,database)'

echo -e "\n${GREEN}✓ Services deployed successfully${NC}"

echo -e "\n${YELLOW}Access the chat-agent service:${NC}"
echo -e "  Local (port-forward): ${GREEN}kubectl port-forward svc/chat-agent 8080:8080${NC}"
echo -e "  Minikube: ${GREEN}minikube service chat-agent${NC}"
