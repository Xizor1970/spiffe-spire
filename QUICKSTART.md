# Quick Start Guide

Get up and running with SPIFFE/SPIRE in 5 minutes!

## Prerequisites

- Minikube installed
- kubectl installed
- Helm installed
- Docker installed

## 1. Start Minikube

```bash
minikube start --driver=docker --cpus=4 --memory=4096
```

## 2. Run Setup Script

```bash
./scripts/setup.sh
```

This script will:
- Enable Minikube registry
- Install SPIRE using Helm
- Build Docker images for services
- Register workloads with SPIRE

## 3. Deploy Services

```bash
./scripts/deploy-services.sh
```

This will deploy both the chat-agent and database services.

## 4. Test the Setup

```bash
./scripts/test.sh
```

This runs automated tests to verify:
- Health endpoint works
- SPIFFE IDs are issued
- mTLS communication between services works

## 5. Try It Out

```bash
# Port forward the chat-agent service
kubectl port-forward svc/chat-agent 8080:8080 &

# Send a message
curl -X POST http://localhost:8080/chat \
  -H "Content-Type: application/json" \
  -d '{"message": "Hello from SPIRE!"}'

# Check the response - you should see a message_id
```

## 6. View Logs

```bash
# Chat agent logs (shows mTLS client side)
kubectl logs -l app=chat-agent -f

# Database logs (shows mTLS server side)
kubectl logs -l app=database -f

# SPIRE Server logs
kubectl logs -n spire-system -l app=spire-server -f
```

## What's Happening?

1. **SPIRE Server** issues X.509 certificates (SVIDs) to workloads
2. **SPIRE Agent** attests workload identities and delivers SVIDs
3. **Chat Agent** receives requests and connects to database using mTLS
4. **Database** validates the chat-agent's SPIFFE ID and accepts connection
5. **SVIDs auto-rotate** every 30 minutes (at 50% of 1-hour TTL)

## Key Concepts

### SPIFFE ID
Unique identity for each workload:
- Chat Agent: `spiffe://example.org/chat-agent`
- Database: `spiffe://example.org/database`

### SVID (SPIFFE Verifiable Identity Document)
X.509 certificate that proves identity:
- Issued by SPIRE Server
- Valid for 1 hour
- Automatically rotated

### mTLS (Mutual TLS)
Both client and server authenticate each other:
- Chat agent proves it's the chat-agent
- Database proves it's the database
- No static credentials needed

## Next Steps

1. Read the [Architecture](ARCHITECTURE.md) to understand the design
2. Review the [Deployment Guide](DEPLOYMENT.md) for production considerations
3. Check the [README](README.md) for detailed documentation

## Cleanup

When you're done:

```bash
./scripts/cleanup.sh
```

This removes all services and SPIRE from your cluster.

## Common Issues

**SPIRE not starting?**
```bash
kubectl logs -n spire-system -l app=spire-server
```

**Services can't get SVIDs?**
```bash
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server entry show
```

**mTLS failing?**
```bash
kubectl logs -l app=chat-agent | grep -i error
kubectl logs -l app=database | grep -i error
```

## Help

For more information:
- [SPIFFE Documentation](https://spiffe.io/docs/)
- [SPIRE Documentation](https://spiffe.io/docs/latest/spire/)
- [GitHub Issues](https://github.com/spiffe/spire/issues)
