# Deployment Guide

## Prerequisites

Before deploying this project, ensure you have the following installed:

### Required Tools

1. **Minikube** (v1.30+)
   ```bash
   # macOS
   brew install minikube

   # Linux
   curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
   sudo install minikube-linux-amd64 /usr/local/bin/minikube
   ```

2. **kubectl** (v1.25+)
   ```bash
   # macOS
   brew install kubectl

   # Linux
   curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
   sudo install kubectl /usr/local/bin/kubectl
   ```

3. **Helm** (v3.0+)
   ```bash
   # macOS
   brew install helm

   # Linux
   curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
   ```

4. **Docker** (v20.0+)
   ```bash
   # Follow instructions at: https://docs.docker.com/get-docker/
   ```

### System Requirements

- CPU: 4+ cores recommended
- Memory: 4GB+ available RAM
- Disk: 20GB+ free space

## Quick Start

### Option 1: Automated Setup (Recommended)

```bash
# Clone the repository
git clone <repository-url>
cd spiffe-spire

# Run the automated setup script
./scripts/setup.sh

# Deploy the services
./scripts/deploy-services.sh

# Test the deployment
./scripts/test.sh
```

### Option 2: Manual Setup

#### Step 1: Start Minikube

```bash
minikube start --driver=docker --cpus=4 --memory=4096
```

Verify Minikube is running:
```bash
minikube status
kubectl cluster-info
```

#### Step 2: Enable Minikube Registry

```bash
minikube addons enable registry
```

#### Step 3: Install SPIRE

```bash
# Add SPIFFE Helm repository
helm repo add spiffe https://spiffe.github.io/helm-charts/
helm repo update

# Install SPIRE
helm install spire spiffe/spire \
  --values k8s/spire/values.yaml \
  --namespace spire-system \
  --create-namespace

# Wait for SPIRE to be ready
kubectl wait --for=condition=ready pod -l app=spire-server -n spire-system --timeout=120s
kubectl wait --for=condition=ready pod -l app=spire-agent -n spire-system --timeout=120s
```

Verify SPIRE installation:
```bash
kubectl get pods -n spire-system
```

Expected output:
```
NAME                            READY   STATUS    RESTARTS   AGE
spire-agent-xxxxx               1/1     Running   0          2m
spire-server-0                  1/1     Running   0          2m
spiffe-csi-driver-xxxxx         2/2     Running   0          2m
```

#### Step 4: Build Service Images

```bash
# Point Docker to Minikube's daemon
eval $(minikube docker-env)

# Build images
./scripts/build-images.sh
```

Verify images are built:
```bash
docker images | grep -E "chat-agent|database"
```

#### Step 5: Register Workloads with SPIRE

```bash
./scripts/register-workloads.sh
```

Verify registrations:
```bash
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server entry show
```

Expected output should show entries for:
- `spiffe://example.org/chat-agent`
- `spiffe://example.org/database`

#### Step 6: Deploy Services

```bash
# Deploy database service
kubectl apply -f k8s/database/

# Wait for database to be ready
kubectl wait --for=condition=ready pod -l app=database --timeout=120s

# Deploy chat-agent service
kubectl apply -f k8s/chat-agent/

# Wait for chat-agent to be ready
kubectl wait --for=condition=ready pod -l app=chat-agent --timeout=120s
```

Verify deployment:
```bash
kubectl get pods
kubectl get svc
```

#### Step 7: Test the Deployment

```bash
./scripts/test.sh
```

Or manually:
```bash
# Port forward chat-agent
kubectl port-forward svc/chat-agent 8080:8080 &

# Test health endpoint
curl http://localhost:8080/health

# Test SPIFFE ID endpoint
curl http://localhost:8080/spiffe-id

# Send a chat message
curl -X POST http://localhost:8080/chat \
  -H "Content-Type: application/json" \
  -d '{"message": "Hello SPIRE!"}'
```

## Deployment Verification

### 1. Check Pod Status

```bash
kubectl get pods -A
```

All pods should be in `Running` state.

### 2. Check SPIRE Server Health

```bash
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server healthcheck
```

### 3. Check SPIRE Agent Health

```bash
kubectl exec -n spire-system -it daemonset/spire-agent -- \
  /opt/spire/bin/spire-agent api fetch
```

### 4. View Service Logs

```bash
# Chat-agent logs
kubectl logs -l app=chat-agent -f

# Database logs
kubectl logs -l app=database -f

# SPIRE Server logs
kubectl logs -n spire-system -l app=spire-server -f

# SPIRE Agent logs
kubectl logs -n spire-system -l app=spire-agent -f
```

### 5. Check SVID Status

Inside a pod:
```bash
# Exec into chat-agent pod
kubectl exec -it $(kubectl get pod -l app=chat-agent -o jsonpath='{.items[0].metadata.name}') -- sh

# Check SPIFFE ID endpoint
curl http://localhost:8080/spiffe-id
```

## Accessing the Services

### Method 1: Port Forward (Recommended for testing)

```bash
kubectl port-forward svc/chat-agent 8080:8080
```

Access at: http://localhost:8080

### Method 2: Minikube Service

```bash
minikube service chat-agent
```

This will open the service in your default browser.

### Method 3: Minikube Tunnel (LoadBalancer support)

```bash
# In a separate terminal
minikube tunnel

# Get the external IP
kubectl get svc chat-agent
```

## Troubleshooting

### SPIRE Server Not Starting

**Symptom**: SPIRE Server pod is in `CrashLoopBackOff`

**Solution**:
```bash
# Check logs
kubectl logs -n spire-system -l app=spire-server

# Common issues:
# 1. PVC not bound - check persistent volume claims
kubectl get pvc -n spire-system

# 2. Config issues - verify values.yaml
kubectl describe pod -n spire-system -l app=spire-server
```

### SPIRE Agent Not Connecting

**Symptom**: SPIRE Agent can't connect to SPIRE Server

**Solution**:
```bash
# Check agent logs
kubectl logs -n spire-system -l app=spire-agent

# Verify server service
kubectl get svc -n spire-system spire-server

# Test connectivity from agent to server
kubectl exec -n spire-system -it daemonset/spire-agent -- nc -zv spire-server 8081
```

### Workload Can't Get SVID

**Symptom**: Service logs show "Unable to create X509Source"

**Solution**:
```bash
# 1. Verify SPIRE Agent socket is mounted
kubectl describe pod -l app=chat-agent

# 2. Check CSI driver is running
kubectl get pods -n spire-system -l app=spiffe-csi-driver

# 3. Verify registration entries exist
kubectl exec -n spire-system spire-server-0 -- \
  /opt/spire/bin/spire-server entry show

# 4. Check service account matches registration
kubectl get sa
```

### mTLS Connection Fails

**Symptom**: Chat-agent can't connect to database

**Solution**:
```bash
# 1. Check both services have SVIDs
kubectl logs -l app=chat-agent | grep "SPIFFE ID"
kubectl logs -l app=database | grep "SPIFFE ID"

# 2. Verify SPIFFE IDs match authorization rules
# Database should authorize: spiffe://example.org/chat-agent
kubectl logs -l app=database | grep -i "authorize"

# 3. Check network connectivity
kubectl exec -it $(kubectl get pod -l app=chat-agent -o jsonpath='{.items[0].metadata.name}') -- \
  nc -zv database 50051

# 4. Check for certificate errors
kubectl logs -l app=chat-agent | grep -i "tls\|certificate\|x509"
```

### Images Not Found

**Symptom**: Pods show `ImagePullBackOff` or `ErrImagePull`

**Solution**:
```bash
# 1. Verify you're using Minikube's Docker daemon
eval $(minikube docker-env)
docker images | grep -E "chat-agent|database"

# 2. Rebuild images
./scripts/build-images.sh

# 3. Update imagePullPolicy to IfNotPresent
# (already set in deployment.yaml)

# 4. Verify image names in deployment manifests
kubectl describe pod -l app=chat-agent
```

### Port Forward Fails

**Symptom**: `kubectl port-forward` returns error

**Solution**:
```bash
# 1. Verify pod is running
kubectl get pods -l app=chat-agent

# 2. Verify service exists
kubectl get svc chat-agent

# 3. Check if port is already in use
lsof -i :8080
# Kill the process if needed

# 4. Try a different local port
kubectl port-forward svc/chat-agent 8081:8080
```

## Performance Tuning

### SPIRE Server

For production deployments:

```yaml
# In k8s/spire/values.yaml
spire-server:
  replicaCount: 3  # Enable HA

  resources:
    requests:
      memory: "512Mi"
      cpu: "500m"
    limits:
      memory: "1Gi"
      cpu: "1000m"

  dataStore:
    sql:
      databaseType: postgres  # Use PostgreSQL instead of SQLite
```

### SPIRE Agent

```yaml
# In k8s/spire/values.yaml
spire-agent:
  resources:
    requests:
      memory: "128Mi"
      cpu: "100m"
    limits:
      memory: "256Mi"
      cpu: "200m"
```

### Service Resources

Adjust in deployment manifests:

```yaml
resources:
  requests:
    memory: "128Mi"
    cpu: "200m"
  limits:
    memory: "256Mi"
    cpu: "500m"
```

## Cleanup

### Remove Services Only

```bash
kubectl delete -f k8s/chat-agent/
kubectl delete -f k8s/database/
```

### Remove Everything (Including SPIRE)

```bash
./scripts/cleanup.sh
```

Or manually:
```bash
kubectl delete -f k8s/chat-agent/
kubectl delete -f k8s/database/
helm uninstall spire -n spire-system
kubectl delete namespace spire-system
minikube stop  # Optional
minikube delete  # Optional - completely removes the cluster
```

## Next Steps

1. **Explore the code**: Review the Go implementation in `services/`
2. **Modify SPIFFE IDs**: Update registration entries in `scripts/register-workloads.sh`
3. **Add more services**: Create additional services that use SPIRE
4. **Enable monitoring**: Add Prometheus/Grafana for SPIRE metrics
5. **Production deployment**: Use managed Kubernetes (EKS, GKE, AKS)

## Additional Resources

- [SPIRE Production Guide](https://spiffe.io/docs/latest/spire/deploying/)
- [SPIRE Kubernetes Quickstart](https://spiffe.io/docs/latest/spire/installing/getting-started-k8s/)
- [go-spiffe Examples](https://github.com/spiffe/go-spiffe/tree/main/v2/examples)
