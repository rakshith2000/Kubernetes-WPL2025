#!/bin/bash

# Fixed Kubernetes Setup Script for Ubuntu (2025)
# This script fixes the repository issue and installs the correct Kubernetes version

set -e

echo "🔧 Fixing Kubernetes installation on Ubuntu VM..."

# Remove old Kubernetes repository if it exists
sudo rm -f /etc/apt/sources.list.d/kubernetes.list
sudo rm -f /etc/apt/keyrings/kubernetes-archive-keyring.gpg

# Clean package cache
sudo apt update

echo "📦 Installing Kubernetes components with correct repository..."

# Add the new Kubernetes repository (2025 method)
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.30/deb/Release.key | sudo gpg --dearmor -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.30/deb/ /' | sudo tee /etc/apt/sources.list.d/kubernetes.list

# Update package index
sudo apt update

# Install Kubernetes components
sudo apt install -y kubelet kubeadm kubectl
sudo apt-mark hold kubelet kubeadm kubectl

# Enable kubelet service
sudo systemctl enable kubelet

echo "✅ Kubernetes components installed successfully!"

# Verify installation
echo "🔍 Verifying installation..."
kubeadm version
kubectl version --client
kubelet --version

echo "✅ All Kubernetes tools installed and ready!"
echo "💡 Next steps:"
echo "   For master node: sudo kubeadm init --pod-network-cidr=10.244.0.0/16 --apiserver-advertise-address=<MASTER_IP>"
echo "   For worker nodes: Use the join command from master node"
echo "   Remember to install CNI plugin on master node"
