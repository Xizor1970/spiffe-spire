#!/bin/bash

# Logs Script
# Displays logs from various components

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "Available log commands:"
echo ""
echo -e "${YELLOW}1. Chat Agent:${NC}"
echo "   kubectl logs -l app=chat-agent -f"
echo ""
echo -e "${YELLOW}2. Database:${NC}"
echo "   kubectl logs -l app=database -f"
echo ""
echo -e "${YELLOW}3. SPIRE Server:${NC}"
echo "   kubectl logs -n spire-system -l app=spire-server -f"
echo ""
echo -e "${YELLOW}4. SPIRE Agent:${NC}"
echo "   kubectl logs -n spire-system -l app=spire-agent -f"
echo ""

# If argument provided, show that component's logs
case "$1" in
    chat|chat-agent)
        kubectl logs -l app=chat-agent -f
        ;;
    db|database)
        kubectl logs -l app=database -f
        ;;
    server|spire-server)
        kubectl logs -n spire-system -l app=spire-server -f
        ;;
    agent|spire-agent)
        kubectl logs -n spire-system -l app=spire-agent -f
        ;;
    *)
        echo "Usage: $0 [chat|database|server|agent]"
        ;;
esac
