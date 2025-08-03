# Complete Kubernetes Deployment Guide for WPL2025 on VMware Ubuntu VMs

## Overview
This guide provides step-by-step instructions to deploy your WPL2025 Flask application on Kubernetes running on Ubuntu VMs in VMware Workstation Pro.

## Architecture
- **Frontend**: Flask web application
- **Database**: PostgreSQL
- **Container**: Docker
- **Orchestration**: Kubernetes
- **Infrastructure**: Ubuntu VMs on VMware Workstation Pro

## Step 1: VMware Environment Setup

### 1.1 Create Ubuntu VMs
Create 3-4 Ubuntu VMs with the following specifications:

**Master Node (1 VM):**
- 4 GB RAM
- 2 vCPUs  
- 50 GB disk space
- Ubuntu 22.04 LTS

**Worker Nodes (2-3 VMs):**
- 2 GB RAM
- 2 vCPUs
- 30 GB disk space
- Ubuntu 22.04 LTS

### 1.2 Network Configuration
Configure all VMs with:
- Bridged networking or NAT with port forwarding
- Static IP addresses (recommended)
- Enable SSH access

Example static IP configuration:
```bash
# Edit netplan configuration
sudo nano /etc/netplan/00-installer-config.yaml

# Example configuration:
network:
  version: 2
  ethernets:
    ens33:  # Your interface name
      dhcp4: false
      addresses: [192.168.1.100/24]  # Adjust for each VM
      gateway4: 192.168.1.1
      nameservers:
        addresses: [8.8.8.8, 8.8.4.4]

# Apply configuration
sudo netplan apply
```

## Step 2: Prepare All VMs

Run this setup script on each VM:

```bash
#!/bin/bash
# Save as setup-vm.sh and run on each VM

echo "🔧 Setting up Ubuntu VM for Kubernetes..."

# Update system
sudo apt update && sudo apt upgrade -y

# Install essential packages
sudo apt install -y curl wget apt-transport-https ca-certificates gnupg lsb-release

# Install Docker
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io
sudo systemctl enable docker
sudo systemctl start docker
sudo usermod -aG docker $USER

# Configure Docker daemon
sudo mkdir -p /etc/docker
cat <<EOF | sudo tee /etc/docker/daemon.json
{
  "exec-opts": ["native.cgroupdriver=systemd"],
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "100m"
  },
  "storage-driver": "overlay2"
}
EOF
sudo systemctl daemon-reload
sudo systemctl restart docker

# Install Kubernetes components (Updated for 2025)
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.30/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.30/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list
sudo apt update
sudo apt install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl

# Disable swap
sudo swapoff -a
sudo sed -i '/ swap / s/^\(.*\)$/#\1/g' /etc/fstab

# Enable kubelet
sudo systemctl enable kubelet

# Configure container runtime
sudo mkdir -p /etc/containerd
containerd config default | sudo tee /etc/containerd/config.toml
sudo systemctl restart containerd
sudo systemctl enable containerd

echo "✅ VM setup completed!"
echo "🔄 Please reboot this VM: sudo reboot"
```

## Step 3: Initialize Kubernetes Cluster

### 3.1 On Master Node

```bash
# Initialize the cluster
sudo kubeadm init --pod-network-cidr=10.244.0.0/16 --apiserver-advertise-address=<MASTER_IP>

# Setup kubeconfig for current user
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown $(id -u):$(id -g) $HOME/.kube/config

# Install Flannel CNI
kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml

# Verify master node
kubectl get nodes
```

### 3.2 On Worker Nodes

```bash
# Use the join command from kubeadm init output
sudo kubeadm join <MASTER_IP>:6443 --token <TOKEN> --discovery-token-ca-cert-hash <HASH>
```

### 3.3 Verify Cluster

```bash
# On master node, check all nodes
kubectl get nodes -o wide

# Should show all nodes in Ready state
```

## Step 4: Deploy WPL2025 Application

### 4.1 Transfer Files to Master Node

Copy your project files to the master node:

```bash
# From your Windows machine, use SCP or similar
# Or clone from git repository on the master node
git clone <your-repo-url>
cd WPL2025-Final
```

### 4.2 Build Docker Image

```bash
# On master node
docker build -t wpl2025:latest .

# Verify image
docker images | grep wpl2025
```

### 4.3 Distribute Image to Worker Nodes

```bash
# Save image
docker save wpl2025:latest -o wpl2025.tar

# Copy to each worker node and load
scp wpl2025.tar user@worker-node-ip:~/
ssh user@worker-node-ip "docker load -i wpl2025.tar"
```

### 4.4 Create Required Directories

```bash
# On all nodes, create directory for PostgreSQL data
sudo mkdir -p /data/postgres
sudo chmod 777 /data/postgres
```

### 4.5 Deploy to Kubernetes

```bash
# Apply all configurations
kubectl apply -f k8s/namespace-config.yaml
kubectl apply -f k8s/secrets.yaml
kubectl apply -f k8s/database.yaml

# Wait for database to be ready
kubectl wait --for=condition=ready pod -l app=postgres --timeout=300s

# Deploy application
kubectl apply -f k8s/deployment.yaml

# Wait for application pods
kubectl wait --for=condition=ready pod -l app=wpl2025 --timeout=300s

# Optional: Apply ingress
kubectl apply -f k8s/ingress.yaml
```

## Step 5: Access Your Application

### 5.1 Check Service Status

```bash
kubectl get services
kubectl get pods -o wide
```

### 5.2 Access Methods

**Method 1: NodePort Service**
```bash
# Modify service to NodePort
kubectl patch service wpl2025-service -p '{"spec":{"type":"NodePort"}}'
kubectl get services

# Access via any node IP and the assigned port
# http://<NODE_IP>:<NODE_PORT>
```

**Method 2: Port Forwarding (for testing)**
```bash
kubectl port-forward service/wpl2025-service 8080:80
# Access via http://localhost:8080 from master node
```

**Method 3: Load Balancer (if available)**
```bash
# If using MetalLB or similar
kubectl get services
# Use the external IP shown
```

## Step 6: Configure Windows Access

### 6.1 Install kubectl on Windows

```powershell
# Using Chocolatey
choco install kubernetes-cli

# Or download binary from Kubernetes releases
```

### 6.2 Copy kubeconfig

```powershell
# Create .kube directory
mkdir $env:USERPROFILE\.kube

# Copy config from master node to:
# C:\Users\<username>\.kube\config
```

### 6.3 Test Access

```powershell
kubectl get nodes
kubectl get pods
```

## Step 7: Monitoring and Management

### 7.1 Useful Commands

```bash
# View pod logs
kubectl logs -l app=wpl2025 --tail=100 -f

# Scale application
kubectl scale deployment wpl2025-app --replicas=5

# Update image
kubectl set image deployment/wpl2025-app wpl2025-container=wpl2025:v2

# Get pod details
kubectl describe pod <pod-name>

# Execute commands in pod
kubectl exec -it <pod-name> -- /bin/bash

# View events
kubectl get events --sort-by=.metadata.creationTimestamp
```

### 7.2 Database Access

```bash
# Connect to PostgreSQL pod
kubectl exec -it <postgres-pod-name> -- psql -U wpluser -d wpl2025

# Backup database
kubectl exec <postgres-pod-name> -- pg_dump -U wpluser wpl2025 > backup.sql

# Restore database
kubectl exec -i <postgres-pod-name> -- psql -U wpluser -d wpl2025 < backup.sql
```

## Step 8: Security and Production Considerations

### 8.1 Update Default Secrets

```bash
# Generate new base64 encoded secrets
echo -n "new-database-password" | base64
echo -n "new-secret-key" | base64

# Update k8s/secrets.yaml with new values
kubectl apply -f k8s/secrets.yaml
kubectl rollout restart deployment/wpl2025-app
kubectl rollout restart deployment/postgres-db
```

### 8.2 Enable HTTPS (Optional)

```bash
# Install cert-manager
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.13.0/cert-manager.yaml

# Configure TLS certificates in ingress
```

### 8.3 Resource Monitoring

```bash
# Install metrics server
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml

# View resource usage
kubectl top nodes
kubectl top pods
```

## Troubleshooting

### Common Issues

1. **Pods stuck in Pending state**
   ```bash
   kubectl describe pod <pod-name>
   # Check for resource constraints or node issues
   ```

2. **Image pull errors**
   ```bash
   # Ensure image exists on all nodes
   docker images | grep wpl2025
   ```

3. **Database connection issues**
   ```bash
   # Check PostgreSQL logs
   kubectl logs <postgres-pod-name>
   
   # Test database connectivity
   kubectl exec -it <app-pod-name> -- nc -zv postgres-service 5432
   ```

4. **Service not accessible**
   ```bash
   # Check service endpoints
   kubectl get endpoints
   
   # Verify pod labels match service selector
   kubectl get pods --show-labels
   ```

### Cleanup

```bash
# Remove all resources
kubectl delete -f k8s/

# Or delete namespace (if using custom namespace)
kubectl delete namespace wpl2025
```

## Next Steps

1. **Set up monitoring**: Install Prometheus and Grafana
2. **Configure backups**: Automated database backups
3. **CI/CD Pipeline**: Automate deployments
4. **High Availability**: Multi-master setup
5. **Storage**: Configure proper persistent storage classes

This completes your WPL2025 deployment on Kubernetes with Ubuntu VMs in VMware Workstation Pro!
