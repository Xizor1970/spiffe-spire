#!/bin/bash

# Cleanup Script
# Removes all deployed resources

set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo "========================================="
echo "Cleaning up SPIFFE/SPIRE Resources"
echo "========================================="

# Confirm deletion
read -p "This will delete all services and SPIRE. Continue? (y/N) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Cleanup cancelled"
    exit 0
fi

# Delete services
echo -e "\n${YELLOW}Deleting services...${NC}"
kubectl delete -f k8s/chat-agent/ --ignore-not-found=true
kubectl delete -f k8s/database/ --ignore-not-found=true
echo -e "${GREEN}✓ Services deleted${NC}"

# Uninstall SPIRE
echo -e "\n${YELLOW}Uninstalling SPIRE...${NC}"
helm uninstall spire -n spire-system --ignore-not-found || true
echo -e "${GREEN}✓ SPIRE uninstalled${NC}"

# Delete namespace
echo -e "\n${YELLOW}Deleting spire-system namespace...${NC}"
kubectl delete namespace spire-system --ignore-not-found=true --timeout=60s
echo -e "${GREEN}✓ Namespace deleted${NC}"

# Optionally stop Minikube
read -p "Do you want to stop Minikube? (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo -e "\n${YELLOW}Stopping Minikube...${NC}"
    minikube stop
    echo -e "${GREEN}✓ Minikube stopped${NC}"
fi

echo -e "\n${GREEN}=========================================${NC}"
echo -e "${GREEN}Cleanup complete!${NC}"
echo -e "${GREEN}=========================================${NC}"
