# WPL2025 Kubernetes Deployment Guide

This guide will help you deploy the WPL2025 Flask application using Kubernetes with Ubuntu VMs in VMware Workstation Pro.

## Prerequisites

### 1. VMware Workstation Pro Setup
- Install VMware Workstation Pro on your Windows 11 machine
- Create 3-4 Ubuntu VMs (minimum requirements per VM):
  - 2 vCPUs
  - 4GB RAM
  - 40GB disk space
  - Ubuntu 20.04 or 22.04 LTS

### 2. Kubernetes Cluster Setup

#### Option A: Using kubeadm (Recommended)

On the master node:
```bash
# Install Docker
sudo apt update
sudo apt install -y docker.io
sudo systemctl enable docker
sudo systemctl start docker

# Install Kubernetes components
sudo apt update
sudo apt install -y apt-transport-https ca-certificates curl
curl -fsSL https://packages.cloud.google.com/apt/doc/apt-key.gpg | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-archive-keyring.gpg
echo "deb [signed-by=/etc/apt/keyrings/kubernetes-archive-keyring.gpg] https://apt.kubernetes.io/ kubernetes-xenial main" | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt update
sudo apt install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl

# Initialize cluster
sudo kubeadm init --pod-network-cidr=10.244.0.0/16

# Setup kubeconfig
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config

# Install CNI (Flannel)
kubectl apply -f https://raw.githubusercontent.com/flannel-io/flannel/master/Documentation/kube-flannel.yml
```

On worker nodes:
```bash
# Install Docker and Kubernetes (same as master)
# Then join the cluster using the command from kubeadm init output
sudo kubeadm join <master-ip>:6443 --token <token> --discovery-token-ca-cert-hash <hash>
```

#### Option B: Using K3s (Lightweight alternative)

On master node:
```bash
curl -sfL https://get.k3s.io | sh -
sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
sudo chown $(id -u):$(id -g) ~/.kube/config
```

On worker nodes:
```bash
curl -sfL https://get.k3s.io | K3S_URL=https://<master-ip>:6443 K3S_TOKEN=<token> sh -
```

### 3. Windows Machine Setup

Install required tools on your Windows 11 machine:

```powershell
# Install kubectl
choco install kubernetes-cli

# Or download from: https://kubernetes.io/docs/tasks/tools/install-kubectl-windows/

# Install Docker Desktop (optional, for building images locally)
# Download from: https://www.docker.com/products/docker-desktop
```

## Deployment Steps

### 1. Configure kubectl

Copy the kubeconfig from your master node to your Windows machine:
```powershell
# Create .kube directory
mkdir $env:USERPROFILE\.kube

# Copy config file from your master node (use SCP or copy manually)
# Place it in: C:\Users\<username>\.kube\config
```

Test connectivity:
```powershell
kubectl get nodes
```

### 2. Update Configuration

Edit the secrets in `k8s/secrets.yaml`:
```bash
# Generate base64 encoded values
echo -n "your-database-url" | base64
echo -n "your-secret-key" | base64
echo -n "your-db-username" | base64
echo -n "your-db-password" | base64
```

### 3. Build and Deploy

#### Option A: Build on Windows and push to nodes
```powershell
# Build image locally
docker build -t wpl2025:latest .

# Save image to tar
docker save wpl2025:latest -o wpl2025.tar

# Copy to each node and load
# On each node:
sudo docker load -i wpl2025.tar
```

#### Option B: Build directly on nodes
Copy your project files to the master node and build there:
```bash
docker build -t wpl2025:latest .
```

### 4. Deploy Application

Run the deployment script:
```powershell
# Windows
.\deploy.bat

# Or manually apply each file:
kubectl apply -f k8s/namespace-config.yaml
kubectl apply -f k8s/secrets.yaml
kubectl apply -f k8s/database.yaml
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/ingress.yaml
```

## Monitoring and Management

### Check Deployment Status
```powershell
# View pods
kubectl get pods -o wide

# View services
kubectl get services

# View logs
kubectl logs -l app=wpl2025 --tail=100

# Describe pod for troubleshooting
kubectl describe pod <pod-name>
```

### Scale Application
```powershell
# Scale to 5 replicas
kubectl scale deployment wpl2025-app --replicas=5

# View scaling status
kubectl get hpa
```

### Access Application

1. **Via LoadBalancer** (if supported):
   ```powershell
   kubectl get services
   # Access via external IP
   ```

2. **Via NodePort**:
   ```powershell
   # Modify service to NodePort type
   kubectl patch service wpl2025-service -p '{"spec":{"type":"NodePort"}}'
   kubectl get services
   # Access via <node-ip>:<node-port>
   ```

3. **Via Port Forward** (development):
   ```powershell
   kubectl port-forward service/wpl2025-service 8080:80
   # Access via http://localhost:8080
   ```

## Troubleshooting

### Common Issues

1. **Image Pull Errors**:
   - Ensure image is available on all nodes
   - Use `imagePullPolicy: Never` for local images

2. **Database Connection Issues**:
   - Check if PostgreSQL pod is running
   - Verify secrets are correctly encoded
   - Check network policies

3. **Resource Issues**:
   - Monitor resource usage: `kubectl top nodes`
   - Adjust resource limits in deployment.yaml

### Useful Commands

```powershell
# Get cluster info
kubectl cluster-info

# Get node details
kubectl describe nodes

# Get pod details
kubectl describe pod <pod-name>

# Execute commands in pod
kubectl exec -it <pod-name> -- /bin/bash

# View events
kubectl get events --sort-by=.metadata.creationTimestamp

# Delete deployment
kubectl delete -f k8s/
```

## Security Considerations

1. **Update Secrets**: Change default passwords and keys
2. **Network Policies**: Implement network segmentation
3. **RBAC**: Set up proper role-based access control
4. **Resource Limits**: Set appropriate CPU/memory limits
5. **Image Security**: Scan images for vulnerabilities

## Production Considerations

1. **Persistent Storage**: Use proper storage classes for database
2. **Backup Strategy**: Implement database backup solutions
3. **Monitoring**: Set up Prometheus and Grafana
4. **Logging**: Configure centralized logging with ELK stack
5. **SSL/TLS**: Configure HTTPS with cert-manager
6. **Load Balancing**: Use proper load balancer configuration

## Next Steps

1. Set up monitoring with Prometheus and Grafana
2. Configure automated backups
3. Implement CI/CD pipeline
4. Set up SSL certificates
5. Configure alerting and notification systems

For support or questions, refer to the Kubernetes documentation or create an issue in the project repository.
