# SPIFFE/SPIRE Zero Trust mTLS Demo

This project demonstrates a Zero Trust architecture using SPIFFE/SPIRE for automatic mTLS authentication between microservices. It includes a chat agent service and a database service that communicate securely with automatic credential rotation.

## Architecture

```
┌─────────────────┐          mTLS           ┌─────────────────┐
│                 │ ◄──────────────────────► │                 │
│  Chat Agent     │     SPIRE-issued        │  Database       │
│  Service        │     SVIDs/X.509         │  Service        │
│                 │                          │                 │
└────────┬────────┘                          └────────┬────────┘
         │                                            │
         │                                            │
         └──────────────┬────────────────────────────┘
                        │
                        ▼
                ┌───────────────┐
                │  SPIRE Agent  │
                └───────┬───────┘
                        │
                        ▼
                ┌───────────────┐
                │ SPIRE Server  │
                └───────────────┘
```

## Features

- **Zero Trust Security**: No static credentials or secrets
- **Automatic mTLS**: SPIRE issues and rotates X.509 certificates automatically
- **Service Identity**: Each service has a unique SPIFFE ID
- **Credential Rotation**: SVIDs are automatically rotated before expiration
- **Kubernetes Native**: Designed for Kubernetes deployments

## Prerequisites

- Minikube (v1.30+) or any Kubernetes cluster
- kubectl (v1.25+)
- Helm (v3.0+)
- Docker (for building custom service images)

## Quick Start

### 1. Start Minikube

```bash
minikube start --driver=docker --cpus=4 --memory=4096
```

### 2. Install SPIRE using Helm

```bash
# Add the SPIFFE Helm repository
helm repo add spiffe https://spiffe.github.io/helm-charts/
helm repo update

# Install SPIRE
helm install spire spiffe/spire \
  --values k8s/spire/values.yaml \
  --namespace spire-system \
  --create-namespace
```

### 3. Verify SPIRE Installation

```bash
kubectl get pods -n spire-system
kubectl logs -n spire-system -l app=spire-server
```

### 4. Deploy the Services

```bash
# Apply SPIRE registration entries
./scripts/register-workloads.sh

# Deploy the database service
kubectl apply -f k8s/database/

# Deploy the chat agent service
kubectl apply -f k8s/chat-agent/
```

### 5. Test the Connection

```bash
# Check the chat agent logs to see mTLS communication
kubectl logs -l app=chat-agent -f

# Port forward to test locally
kubectl port-forward svc/chat-agent 8080:8080

# Test the endpoint
curl http://localhost:8080/health
curl http://localhost:8080/chat -d '{"message": "Hello!"}'
```

## Project Structure

```
.
├── README.md
├── k8s/
│   ├── spire/
│   │   ├── values.yaml           # Helm values for SPIRE
│   │   └── registration.yaml     # SPIRE workload registration
│   ├── chat-agent/
│   │   ├── deployment.yaml       # Chat agent deployment
│   │   └── service.yaml          # Chat agent service
│   └── database/
│       ├── deployment.yaml       # Database deployment
│       └── service.yaml          # Database service
├── services/
│   ├── chat-agent/
│   │   ├── Dockerfile
│   │   ├── main.go
│   │   ├── go.mod
│   │   └── go.sum
│   └── database/
│       ├── Dockerfile
│       ├── main.go
│       ├── go.mod
│       └── go.sum
└── scripts/
    ├── register-workloads.sh     # Register workloads with SPIRE
    ├── build-images.sh           # Build Docker images
    └── cleanup.sh                # Cleanup resources
```

## How It Works

### SPIFFE IDs

Each service is assigned a unique SPIFFE ID:

- Chat Agent: `spiffe://example.org/chat-agent`
- Database: `spiffe://example.org/database`

### Workload Attestation

SPIRE uses Kubernetes workload attestation to automatically identify workloads:

- **k8s_sat**: Kubernetes Service Account Token attestation
- **k8s_psat**: Kubernetes Projected Service Account Token attestation

### mTLS Flow

1. Services start and connect to the local SPIRE Agent via Unix domain socket
2. SPIRE Agent verifies the workload's identity using Kubernetes attestation
3. SPIRE Agent fetches an SVID (X.509 certificate + private key) from SPIRE Server
4. Services use the SVID to establish mTLS connections
5. SVIDs are automatically rotated before expiration

## Service Details

### Chat Agent Service

A simple HTTP service that:
- Accepts chat messages via REST API
- Stores messages in the database service using mTLS
- Exposes health check endpoint

### Database Service

A gRPC service that:
- Stores chat messages
- Requires mTLS authentication from clients
- Only accepts connections from verified SPIFFE IDs

## Security Considerations

- SVIDs are stored in memory only, never on disk
- Default TTL for SVIDs is 1 hour with automatic rotation at 50% lifetime
- Each service validates the peer's SPIFFE ID during mTLS handshake
- No static credentials or secrets are used

## Troubleshooting

### Check SPIRE Server logs
```bash
kubectl logs -n spire-system -l app=spire-server
```

### Check SPIRE Agent logs
```bash
kubectl logs -n spire-system -l app=spire-agent
```

### Verify workload registration
```bash
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server entry show
```

### Test SPIRE Agent connectivity
```bash
kubectl exec -n spire-system -it daemonset/spire-agent -- \
  /opt/spire/bin/spire-agent api fetch
```

## Cleanup

```bash
./scripts/cleanup.sh
```

Or manually:

```bash
kubectl delete -f k8s/chat-agent/
kubectl delete -f k8s/database/
helm uninstall spire -n spire-system
kubectl delete namespace spire-system
```

## Additional Resources

- [SPIFFE Documentation](https://spiffe.io/docs/)
- [SPIRE Documentation](https://spiffe.io/docs/latest/spire/)
- [SPIRE Helm Charts](https://github.com/spiffe/helm-charts)
- [SPIRE Examples](https://github.com/spiffe/spire-examples)

## License

MIT
