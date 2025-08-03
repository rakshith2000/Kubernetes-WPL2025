#!/bin/bash

# WPL2025 Complete Deployment Script for Kubernetes
# This script automates the entire deployment process

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Function to print colored output
print_header() {
    echo -e "${PURPLE}================================================${NC}"
    echo -e "${PURPLE}$1${NC}"
    echo -e "${PURPLE}================================================${NC}"
}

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

print_step() {
    echo -e "${CYAN}[STEP]${NC} $1"
}

check_prerequisites() {
    # Check kubectl
    if ! command -v kubectl &> /dev/null; then
        print_error "kubectl is not installed. Please install kubectl first."
        exit 1
    fi

    # Check Docker
    if ! command -v docker &> /dev/null; then
        print_error "Docker is not installed. Please install Docker first."
        exit 1
    fi

    # Enhanced cluster connectivity check
    print_status "Checking cluster connectivity..."
    local retry_count=0
    local max_retries=3

    while [ $retry_count -lt $max_retries ]; do
        if kubectl cluster-info &> /dev/null; then
            print_success "✅ Kubernetes cluster is accessible!"
            break
        else
            retry_count=$((retry_count + 1))
            print_warning "❌ Cannot connect to cluster (attempt $retry_count/$max_retries)"

            if [ $retry_count -lt $max_retries ]; then
                print_status "🔄 Restarting kubelet and retrying..."
                sudo systemctl restart kubelet
                sleep 15
            else
                print_error "Cannot connect to Kubernetes cluster after $max_retries attempts."
                print_error "Manual fix: sudo systemctl restart kubelet && sleep 15"
                print_error "Then verify: kubectl get nodes"
                exit 1
            fi
        fi
    done

    # Check if required directories exist
    if [ ! -d "k8s" ]; then
        print_error "k8s directory not found. Please run this script from the project root."
        exit 1
    fi

    print_success "All prerequisites met!"
}

ensure_storage_directories() {
    print_status "Ensuring storage directories exist on all nodes..."

    # Get all node names
    local nodes=$(kubectl get nodes -o jsonpath='{.items[*].metadata.name}')

    for node in $nodes; do
        print_status "Checking storage on node: $node"

        # For hostPath storage, we need to ensure the directory exists
        if [ "$node" = "$(hostname)" ]; then
            # Local node (master)
            sudo mkdir -p /data/postgres
            sudo chmod 777 /data/postgres
            print_success "Storage directory created on $node"
        else
            # Remote node - you might need to adjust this based on your setup
            print_warning "Please ensure /data/postgres exists on node: $node"
        fi
    done
}

create_namespace_config() {
    print_status "Creating namespace and configuration..."

    # Check if namespace already exists
    if kubectl get namespace wpl2025 &> /dev/null; then
        print_warning "Namespace 'wpl2025' already exists, skipping creation"
    else
        if kubectl apply -f k8s/namespace-config.yaml; then
            print_success "Namespace and configuration created!"
        else
            print_error "Failed to create namespace and configuration"
            exit 1
        fi
    fi

    # Wait for namespace to be ready
    kubectl wait --for=condition=Active namespace/wpl2025 --timeout=30s || true

    # Verify namespace is active
    if kubectl get namespace wpl2025 -o jsonpath='{.status.phase}' | grep -q "Active"; then
        print_success "Namespace is active and ready!"
    else
        print_warning "Namespace may not be fully ready, but continuing..."
    fi
}

create_secrets() {
    print_status "Creating application secrets..."

    kubectl apply -f k8s/secrets.yaml

    # Verify secrets were created
    if kubectl get secrets wpl2025-secrets postgres-secrets &> /dev/null; then
        print_success "Secrets created successfully!"
    else
        print_warning "Some secrets may not have been created properly"
    fi
}

deploy_database() {
    print_status "Deploying PostgreSQL database..."

    # Ensure storage directories exist
    ensure_storage_directories

    # Apply database configuration
    kubectl apply -f k8s/database.yaml

    # Wait for database to be ready
    print_status "Waiting for database to be ready (this may take a few minutes)..."

    # Wait for PVC to be bound
    kubectl wait --for=condition=Bound pvc/postgres-pvc --timeout=120s

    # Wait for database pod to be ready
    if kubectl wait --for=condition=ready pod -l app=postgres --timeout=300s; then
        print_success "Database deployed and ready!"
    else
        print_error "Database deployment failed or timed out"
        kubectl get pods -l app=postgres
        kubectl describe pod -l app=postgres
        exit 1
    fi
}

# Main deployment function
main() {
    print_header "WPL2025 Kubernetes Deployment Starting..."

    # Step 1: Prerequisites check
    print_step "1/8 Checking prerequisites..."
    check_prerequisites

    # Step 2: Build Docker image
    print_step "2/8 Building Docker image..."
    build_docker_image

    # Step 3: Create namespace and config
    print_step "3/8 Creating namespace and configuration..."
    create_namespace_config

    # Step 4: Create secrets
    print_step "4/8 Creating secrets..."
    create_secrets

    # Step 5: Deploy database
    print_step "5/8 Deploying PostgreSQL database..."
    deploy_database

    # Step 6: Deploy application
    print_step "6/8 Deploying WPL2025 application..."
    deploy_application

    # Step 7: Setup ingress (optional)
    print_step "7/8 Setting up ingress..."
    setup_ingress

    # Step 8: Final verification
    print_step "8/8 Verifying deployment..."
    verify_deployment

    print_success "Deployment completed successfully!"
    show_access_info
}

# Handle script interruption
trap 'print_error "Deployment interrupted!"; exit 1' INT TERM

# Run main function
main "$@"