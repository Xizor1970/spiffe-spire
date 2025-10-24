#!/bin/bash

# Build Docker Images Script
# Builds the chat-agent and database service images and pushes to Minikube registry

set -e

echo "Building service Docker images..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Point Docker to Minikube's Docker daemon
echo -e "${YELLOW}Configuring Docker to use Minikube's daemon...${NC}"
eval $(minikube docker-env)

# Build chat-agent image
echo -e "\n${YELLOW}Building chat-agent image...${NC}"
docker build -t chat-agent:latest services/chat-agent/
docker tag chat-agent:latest localhost:5000/chat-agent:latest
echo -e "${GREEN}✓ chat-agent image built${NC}"

# Build database image
echo -e "\n${YELLOW}Building database image...${NC}"
docker build -t database:latest services/database/
docker tag database:latest localhost:5000/database:latest
echo -e "${GREEN}✓ database image built${NC}"

# Alternative: Push to Minikube registry (if using registry addon)
# Get the registry port
# REGISTRY_PORT=$(kubectl get service registry -n kube-system -o jsonpath='{.spec.ports[0].nodePort}')
# docker tag chat-agent:latest localhost:${REGISTRY_PORT}/chat-agent:latest
# docker push localhost:${REGISTRY_PORT}/chat-agent:latest
# docker tag database:latest localhost:${REGISTRY_PORT}/database:latest
# docker push localhost:${REGISTRY_PORT}/database:latest

echo -e "\n${GREEN}✓ All images built successfully${NC}"
echo -e "\nImages:"
echo -e "  - localhost:5000/chat-agent:latest"
echo -e "  - localhost:5000/database:latest"
