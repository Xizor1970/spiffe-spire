#!/bin/bash

# SPIFFE/SPIRE Setup Script
# This script sets up the complete environment including Minikube, SPIRE, and services

set -e

echo "========================================="
echo "SPIFFE/SPIRE Zero Trust Setup"
echo "========================================="

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Check prerequisites
echo -e "\n${YELLOW}[1/7] Checking prerequisites...${NC}"

command -v minikube >/dev/null 2>&1 || {
    echo -e "${RED}Error: minikube is not installed${NC}"
    echo "Please install minikube: https://minikube.sigs.k8s.io/docs/start/"
    exit 1
}

command -v kubectl >/dev/null 2>&1 || {
    echo -e "${RED}Error: kubectl is not installed${NC}"
    echo "Please install kubectl: https://kubernetes.io/docs/tasks/tools/"
    exit 1
}

command -v helm >/dev/null 2>&1 || {
    echo -e "${RED}Error: helm is not installed${NC}"
    echo "Please install helm: https://helm.sh/docs/intro/install/"
    exit 1
}

command -v docker >/dev/null 2>&1 || {
    echo -e "${RED}Error: docker is not installed${NC}"
    echo "Please install docker: https://docs.docker.com/get-docker/"
    exit 1
}

echo -e "${GREEN}✓ All prerequisites met${NC}"

# Start Minikube
echo -e "\n${YELLOW}[2/7] Starting Minikube...${NC}"

if minikube status >/dev/null 2>&1; then
    echo -e "${GREEN}✓ Minikube is already running${NC}"
else
    echo "Starting Minikube cluster..."
    minikube start --driver=docker --cpus=4 --memory=4096
    echo -e "${GREEN}✓ Minikube started${NC}"
fi

# Enable Minikube registry addon
echo -e "\n${YELLOW}[3/7] Enabling Minikube registry...${NC}"
minikube addons enable registry
echo -e "${GREEN}✓ Registry enabled${NC}"

# Install SPIRE
echo -e "\n${YELLOW}[4/7] Installing SPIRE...${NC}"

# Add SPIFFE Helm repo
helm repo add spiffe https://spiffe.github.io/helm-charts/ 2>/dev/null || true
helm repo update

# Install or upgrade SPIRE
if helm status spire -n spire-system >/dev/null 2>&1; then
    echo "SPIRE already installed, upgrading..."
    helm upgrade spire spiffe/spire \
        --values k8s/spire/values.yaml \
        --namespace spire-system
else
    echo "Installing SPIRE..."
    helm install spire spiffe/spire \
        --values k8s/spire/values.yaml \
        --namespace spire-system \
        --create-namespace
fi

echo -e "${GREEN}✓ SPIRE installed${NC}"

# Wait for SPIRE to be ready
echo -e "\n${YELLOW}[5/7] Waiting for SPIRE to be ready...${NC}"
kubectl wait --for=condition=ready pod -l app=spire-server -n spire-system --timeout=120s
kubectl wait --for=condition=ready pod -l app=spire-agent -n spire-system --timeout=120s
echo -e "${GREEN}✓ SPIRE is ready${NC}"

# Build and push service images
echo -e "\n${YELLOW}[6/7] Building service images...${NC}"
./scripts/build-images.sh

# Register workloads with SPIRE
echo -e "\n${YELLOW}[7/7] Registering workloads with SPIRE...${NC}"
./scripts/register-workloads.sh

echo -e "\n${GREEN}=========================================${NC}"
echo -e "${GREEN}Setup Complete!${NC}"
echo -e "${GREEN}=========================================${NC}"

echo -e "\nNext steps:"
echo -e "  1. Deploy services: ${YELLOW}kubectl apply -f k8s/database/ && kubectl apply -f k8s/chat-agent/${NC}"
echo -e "  2. Check status: ${YELLOW}kubectl get pods${NC}"
echo -e "  3. View logs: ${YELLOW}kubectl logs -l app=chat-agent -f${NC}"
echo -e "  4. Test the service: ${YELLOW}./scripts/test.sh${NC}"
echo -e "  5. Access chat-agent: ${YELLOW}minikube service chat-agent${NC}"
