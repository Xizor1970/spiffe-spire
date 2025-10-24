# Architecture Overview

## SPIFFE/SPIRE Zero Trust Architecture

This project demonstrates a Zero Trust security model using SPIFFE (Secure Production Identity Framework for Everyone) and SPIRE (the SPIFFE Runtime Environment).

## Components

### 1. SPIRE Server

The SPIRE Server is responsible for:
- Managing workload identities (SPIFFE IDs)
- Issuing X.509-SVID certificates to authenticated workloads
- Maintaining the trust bundle
- Validating workload attestation

**Deployment**: StatefulSet in the `spire-system` namespace

### 2. SPIRE Agent

The SPIRE Agent runs on each node as a DaemonSet and:
- Attests workloads running on the node
- Retrieves SVIDs from the SPIRE Server
- Exposes the Workload API via Unix domain socket
- Automatically rotates SVIDs before expiration

**Deployment**: DaemonSet in the `spire-system` namespace

### 3. Chat Agent Service

A REST API service that:
- Receives chat messages via HTTP POST
- Authenticates to the database using mTLS with SPIRE-issued certificates
- Demonstrates client-side SPIFFE/SPIRE integration

**SPIFFE ID**: `spiffe://example.org/chat-agent`

**Technology Stack**:
- Go 1.21
- go-spiffe/v2 SDK
- HTTP REST API
- gRPC client

### 4. Database Service

A gRPC service that:
- Stores chat messages in memory
- Requires mTLS authentication from clients
- Validates client SPIFFE IDs
- Demonstrates server-side SPIFFE/SPIRE integration

**SPIFFE ID**: `spiffe://example.org/database`

**Technology Stack**:
- Go 1.21
- go-spiffe/v2 SDK
- gRPC server
- Protocol Buffers

## Security Model

### Zero Trust Principles

1. **Never Trust, Always Verify**: Every request is authenticated and authorized
2. **Least Privilege**: Services only have access to what they need
3. **Assume Breach**: Security controls limit lateral movement
4. **Verify Explicitly**: All connections use cryptographic identities

### Identity Management

```
┌─────────────────────────────────────────────────────────────┐
│                        SPIRE Server                          │
│  - Issues SVIDs (X.509 certificates)                        │
│  - Manages trust domain (example.org)                        │
│  - Validates attestation                                     │
└────────────────────┬────────────────────────────────────────┘
                     │
                     │ gRPC
                     │
         ┌───────────┴───────────┐
         │                       │
         ▼                       ▼
┌─────────────────┐     ┌─────────────────┐
│  SPIRE Agent    │     │  SPIRE Agent    │
│  (Node 1)       │     │  (Node 2)       │
└────────┬────────┘     └────────┬────────┘
         │                       │
         │ Unix Socket           │ Unix Socket
         │                       │
         ▼                       ▼
┌─────────────────┐     ┌─────────────────┐
│  Chat Agent     │────►│  Database       │
│  Pod            │ mTLS│  Pod            │
└─────────────────┘     └─────────────────┘
```

### Workload Attestation

Kubernetes-based attestation using:

1. **Service Account Tokens** (k8s_psat)
   - SPIRE Agent validates the pod's service account token
   - Projected Service Account Token (PSAT) for enhanced security

2. **Pod Selectors**
   - Namespace: `default`
   - Service Account: `chat-agent` or `database`
   - Pod Labels: `app=chat-agent` or `app=database`

### Certificate Lifecycle

```
1. Workload starts ──────────────────────────────────────────┐
                                                              │
2. SPIRE Agent attests workload identity                      │
   - Validates Kubernetes Service Account                     │
   - Checks pod labels and namespace                          │
                                                              │
3. SPIRE Agent requests SVID from Server                      │
   - Server validates attestation                             │
   - Server issues X.509 certificate (SVID)                   │
                                                              │
4. Workload receives SVID ◄──────────────────────────────────┘
   - Certificate valid for 1 hour (TTL)
   - Private key never leaves memory
   - Certificate and key available via Workload API

5. Automatic Rotation (at 50% TTL = 30 minutes)
   - SPIRE Agent fetches new SVID
   - Workload automatically uses new certificate
   - No service interruption

6. mTLS Connection
   - Client presents its SVID
   - Server validates client's SPIFFE ID
   - Server presents its SVID
   - Client validates server's SPIFFE ID
   - Encrypted communication established
```

### mTLS Authentication Flow

```
Chat Agent                                    Database
    │                                            │
    │ 1. Get SVID from SPIRE Agent               │
    │◄───────────────────────────                │
    │                                            │
    │ 2. Establish TLS connection                │
    ├───────────────────────────────────────────►│
    │                                            │
    │ 3. Present X.509 SVID                      │
    │    (spiffe://example.org/chat-agent)       │
    ├───────────────────────────────────────────►│
    │                                            │
    │                                            │ 4. Validate SPIFFE ID
    │                                            │    against allowed list
    │                                            │
    │                             5. Present SVID│
    │    (spiffe://example.org/database)         │
    │◄───────────────────────────────────────────┤
    │                                            │
    │ 6. Validate SPIFFE ID                      │
    │                                            │
    │ 7. mTLS connection established             │
    │◄──────────────────────────────────────────►│
    │                                            │
    │ 8. gRPC: StoreMessage(message)             │
    ├───────────────────────────────────────────►│
    │                                            │
    │ 9. Response: {message_id, success}         │
    │◄───────────────────────────────────────────┤
    │                                            │
```

## Key Features

### 1. No Static Credentials

- No passwords, API keys, or long-lived tokens
- All authentication based on cryptographic identities
- Credentials automatically rotated

### 2. Fine-Grained Authorization

- Services validate peer SPIFFE IDs
- Database only accepts connections from chat-agent
- Centrally managed authorization policies

### 3. Automatic Credential Rotation

- SVIDs rotate at 50% of their lifetime (30 minutes for 1-hour TTL)
- No service downtime during rotation
- Automatic by SPIRE Agent

### 4. Cryptographic Identity

- Each workload has a unique SPIFFE ID
- Identity based on workload attributes (namespace, service account, labels)
- Identity independent of network location

### 5. Audit Trail

- All SVID issuance logged by SPIRE Server
- All connections can be traced to specific workloads
- Complete audit trail of service-to-service communication

## Trust Domain

All identities in this demo belong to the trust domain: `example.org`

SPIFFE IDs follow the format:
```
spiffe://<trust-domain>/<workload-path>
```

Examples:
- `spiffe://example.org/chat-agent`
- `spiffe://example.org/database`
- `spiffe://example.org/spire/agent/k8s_psat/demo-cluster`

## Security Considerations

### Production Recommendations

1. **Use a production-grade data store** for SPIRE Server (PostgreSQL, MySQL)
2. **Enable SPIRE Server HA** with multiple replicas
3. **Use cloud KMS** for key management (AWS KMS, GCP KMS, Azure Key Vault)
4. **Enable SPIRE Agent node attestation** verification
5. **Configure shorter SVID TTLs** for highly sensitive workloads
6. **Enable SPIRE metrics** and monitoring
7. **Implement SPIRE backup** and disaster recovery
8. **Use SPIRE federation** for multi-cluster deployments

### Current Demo Limitations

- SQLite data store (not HA)
- Single SPIRE Server instance
- Disk-based key manager
- Relaxed node attestation (skipKubeletVerification: true)
- In-memory message storage

## Scalability

SPIRE is designed for scale:

- **SPIRE Server**: Can handle 10,000s of workloads
- **SPIRE Agent**: One per node, low resource overhead
- **SVID issuance**: Sub-second for most cases
- **SVID caching**: Workloads cache SVIDs, reducing load

## Observability

Monitor SPIRE health:

```bash
# SPIRE Server logs
kubectl logs -n spire-system -l app=spire-server

# SPIRE Agent logs
kubectl logs -n spire-system -l app=spire-agent

# Check SVID status from within a pod
kubectl exec -it <pod-name> -- \
  cat /run/spire/sockets/agent.sock

# SPIRE Server health check
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server healthcheck
```

## References

- [SPIFFE Specification](https://github.com/spiffe/spiffe)
- [SPIRE Documentation](https://spiffe.io/docs/latest/spire/)
- [go-spiffe Library](https://github.com/spiffe/go-spiffe)
- [SPIRE Examples](https://github.com/spiffe/spire-examples)
