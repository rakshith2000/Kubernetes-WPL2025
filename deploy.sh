#!/bin/bash

# WPL2025 Kubernetes Deployment Script
# This script sets up the entire WPL2025 application on Kubernetes

set -e

echo "🚀 Starting WPL2025 Kubernetes Deployment..."

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if kubectl is installed
if ! command -v kubectl &> /dev/null; then
    print_error "kubectl is not installed. Please install kubectl first."
    exit 1
fi

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    print_error "Docker is not installed. Please install Docker first."
    exit 1
fi

# Check if cluster is accessible
if ! kubectl cluster-info &> /dev/null; then
    print_error "Cannot connect to Kubernetes cluster. Please check your kubeconfig."
    exit 1
fi

print_success "Prerequisites check passed!"

# Build Docker image
print_status "Building Docker image..."
docker build -t wpl2025:latest .
if [ $? -eq 0 ]; then
    print_success "Docker image built successfully!"
else
    print_error "Failed to build Docker image"
    exit 1
fi

# Create namespace
print_status "Creating namespace and configmap..."
kubectl apply -f k8s/namespace-config.yaml

# Create secrets
print_status "Creating secrets..."
kubectl apply -f k8s/secrets.yaml

# Deploy database
print_status "Deploying PostgreSQL database..."
kubectl apply -f k8s/database.yaml

# Wait for database to be ready
print_status "Waiting for database to be ready..."
kubectl wait --for=condition=ready pod -l app=postgres --timeout=300s

# Deploy application
print_status "Deploying WPL2025 application..."
kubectl apply -f k8s/deployment.yaml

# Wait for application to be ready
print_status "Waiting for application to be ready..."
kubectl wait --for=condition=ready pod -l app=wpl2025 --timeout=300s

# Create ingress (optional)
print_status "Creating ingress..."
kubectl apply -f k8s/ingress.yaml

# Get service information
print_status "Getting service information..."
kubectl get services

print_success "🎉 WPL2025 deployment completed successfully!"
print_status "Application is accessible via the LoadBalancer service."
print_status "Run 'kubectl get services' to get the external IP address."
print_status "Run 'kubectl get pods' to check pod status."
print_status "Run 'kubectl logs -l app=wpl2025' to view application logs."

# Show useful commands
echo ""
echo "📋 Useful commands:"
echo "  View pods: kubectl get pods"
echo "  View services: kubectl get services"
echo "  View logs: kubectl logs -l app=wpl2025"
echo "  Scale app: kubectl scale deployment wpl2025-app --replicas=5"
echo "  Delete deployment: kubectl delete -f k8s/"
