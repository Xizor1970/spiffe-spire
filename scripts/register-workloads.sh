#!/bin/bash

# Register Workloads with SPIRE
# This script creates registration entries for the chat-agent and database services

set -e

echo "Registering workloads with SPIRE Server..."

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

# Get the SPIRE server pod name
SPIRE_SERVER_POD=$(kubectl get pod -n spire-system -l app=spire-server -o jsonpath='{.items[0].metadata.name}')

if [ -z "$SPIRE_SERVER_POD" ]; then
    echo -e "${RED}Error: SPIRE server pod not found${NC}"
    exit 1
fi

echo -e "${YELLOW}Using SPIRE server pod: $SPIRE_SERVER_POD${NC}"

# Function to create registration entry
create_entry() {
    local service_name=$1
    local spiffe_id=$2
    local namespace=$3
    local service_account=$4

    echo -e "\n${YELLOW}Registering $service_name...${NC}"

    # Check if entry already exists
    if kubectl exec -n spire-system "$SPIRE_SERVER_POD" -- \
        /opt/spire/bin/spire-server entry show -spiffeID "$spiffe_id" 2>/dev/null | grep -q "$spiffe_id"; then
        echo -e "${YELLOW}Entry for $service_name already exists, deleting old entry...${NC}"
        kubectl exec -n spire-system "$SPIRE_SERVER_POD" -- \
            /opt/spire/bin/spire-server entry delete -spiffeID "$spiffe_id"
    fi

    # Create new entry
    kubectl exec -n spire-system "$SPIRE_SERVER_POD" -- \
        /opt/spire/bin/spire-server entry create \
        -spiffeID "$spiffe_id" \
        -parentID "spiffe://example.org/spire/agent/k8s_psat/demo-cluster" \
        -selector "k8s:ns:$namespace" \
        -selector "k8s:sa:$service_account" \
        -selector "k8s:pod-label:app:$service_name" \
        -ttl 3600

    echo -e "${GREEN}✓ $service_name registered${NC}"
}

# Register chat-agent
create_entry "chat-agent" "spiffe://example.org/chat-agent" "default" "chat-agent"

# Register database
create_entry "database" "spiffe://example.org/database" "default" "database"

# Show all entries
echo -e "\n${YELLOW}Current registration entries:${NC}"
kubectl exec -n spire-system "$SPIRE_SERVER_POD" -- \
    /opt/spire/bin/spire-server entry show

echo -e "\n${GREEN}✓ Workload registration complete${NC}"
