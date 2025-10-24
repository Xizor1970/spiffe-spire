#!/bin/bash

# Test Script
# Tests the chat-agent and database services

set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo "========================================="
echo "Testing SPIFFE/SPIRE Services"
echo "========================================="

# Port forward chat-agent service in the background
echo -e "\n${YELLOW}Setting up port forwarding...${NC}"
kubectl port-forward svc/chat-agent 8080:8080 >/dev/null 2>&1 &
PF_PID=$!

# Cleanup function
cleanup() {
    echo -e "\n${YELLOW}Cleaning up...${NC}"
    kill $PF_PID 2>/dev/null || true
}

trap cleanup EXIT

# Wait for port forward to be ready
sleep 3

# Test health endpoint
echo -e "\n${YELLOW}[1/3] Testing health endpoint...${NC}"
HEALTH_RESPONSE=$(curl -s http://localhost:8080/health)
if echo "$HEALTH_RESPONSE" | grep -q "healthy"; then
    echo -e "${GREEN}✓ Health check passed${NC}"
    echo "$HEALTH_RESPONSE" | python3 -m json.tool || echo "$HEALTH_RESPONSE"
else
    echo -e "${RED}✗ Health check failed${NC}"
    exit 1
fi

# Test SPIFFE ID endpoint
echo -e "\n${YELLOW}[2/3] Testing SPIFFE ID endpoint...${NC}"
SPIFFE_RESPONSE=$(curl -s http://localhost:8080/spiffe-id)
if echo "$SPIFFE_RESPONSE" | grep -q "spiffe://"; then
    echo -e "${GREEN}✓ SPIFFE ID retrieved${NC}"
    echo "$SPIFFE_RESPONSE" | python3 -m json.tool || echo "$SPIFFE_RESPONSE"
else
    echo -e "${RED}✗ SPIFFE ID retrieval failed${NC}"
    exit 1
fi

# Test chat endpoint (mTLS communication with database)
echo -e "\n${YELLOW}[3/3] Testing chat endpoint (mTLS to database)...${NC}"
CHAT_RESPONSE=$(curl -s -X POST http://localhost:8080/chat \
    -H "Content-Type: application/json" \
    -d '{"message": "Hello from SPIFFE/SPIRE test!"}')

if echo "$CHAT_RESPONSE" | grep -q "message_id"; then
    echo -e "${GREEN}✓ Chat message stored successfully via mTLS${NC}"
    echo "$CHAT_RESPONSE" | python3 -m json.tool || echo "$CHAT_RESPONSE"
else
    echo -e "${RED}✗ Chat message storage failed${NC}"
    exit 1
fi

echo -e "\n${GREEN}=========================================${NC}"
echo -e "${GREEN}All tests passed!${NC}"
echo -e "${GREEN}=========================================${NC}"

echo -e "\n${YELLOW}Check the logs to see mTLS in action:${NC}"
echo -e "  Chat-agent: ${GREEN}kubectl logs -l app=chat-agent -f${NC}"
echo -e "  Database: ${GREEN}kubectl logs -l app=database -f${NC}"
echo -e "  SPIRE Server: ${GREEN}kubectl logs -n spire-system -l app=spire-server -f${NC}"
echo -e "  SPIRE Agent: ${GREEN}kubectl logs -n spire-system -l app=spire-agent -f${NC}"
