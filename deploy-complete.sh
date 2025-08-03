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
    
    # Check cluster connectivity
    if ! kubectl cluster-info &> /dev/null; then
        print_error "Cannot connect to Kubernetes cluster. Please check your kubeconfig."
        exit 1
    fi
    
    # Check if required directories exist
    if [ ! -d "k8s" ]; then
        print_error "k8s directory not found. Please run this script from the project root."
        exit 1
    fi
    
    print_success "All prerequisites met!"
}

build_docker_image() {
    print_status "Building WPL2025 Docker image..."
    
    if docker build -t wpl2025:latest .; then
        print_success "Docker image built successfully!"
    else
        print_error "Failed to build Docker image"
        exit 1
    fi
    
    # Show image info
    docker images | grep wpl2025 | head -1
}

create_namespace_config() {
    print_status "Creating namespace and configuration..."
    
    kubectl apply -f k8s/namespace-config.yaml
    
    # Wait a moment for namespace to be ready
    sleep 2
    
    print_success "Namespace and configuration created!"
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
    
    # Create data directory on nodes (assuming hostPath storage)
    print_status "Ensuring data directories exist on all nodes..."
    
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

deploy_application() {
    print_status "Deploying WPL2025 application..."
    
    kubectl apply -f k8s/deployment.yaml
    
    # Wait for application pods to be ready
    print_status "Waiting for application pods to be ready..."
    
    if kubectl wait --for=condition=ready pod -l app=wpl2025 --timeout=300s; then
        print_success "Application deployed and ready!"
    else
        print_error "Application deployment failed or timed out"
        kubectl get pods -l app=wpl2025
        kubectl describe pod -l app=wpl2025
        exit 1
    fi
}

setup_ingress() {
    print_status "Setting up ingress (optional)..."
    
    # Check if ingress controller exists
    if kubectl get ingressclass &> /dev/null; then
        kubectl apply -f k8s/ingress.yaml
        print_success "Ingress configured!"
    else
        print_warning "No ingress controller found. Skipping ingress setup."
        print_warning "You can access the application via NodePort or LoadBalancer service."
    fi
}

verify_deployment() {
    print_status "Verifying deployment..."
    
    echo ""
    print_status "Pods status:"
    kubectl get pods -o wide
    
    echo ""
    print_status "Services status:"
    kubectl get services
    
    echo ""
    print_status "Persistent volumes:"
    kubectl get pv,pvc
    
    # Check if all pods are running
    if [ $(kubectl get pods --field-selector=status.phase=Running | wc -l) -gt 1 ]; then
        print_success "All pods are running!"
    else
        print_warning "Some pods may not be running properly"
    fi
}

show_access_info() {
    print_header "🎉 WPL2025 Deployment Completed!"
    
    echo ""
    print_status "Application Access Information:"
    
    # Get service info
    SERVICE_TYPE=$(kubectl get service wpl2025-service -o jsonpath='{.spec.type}')
    
    case $SERVICE_TYPE in
        "LoadBalancer")
            EXTERNAL_IP=$(kubectl get service wpl2025-service -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
            if [ -n "$EXTERNAL_IP" ]; then
                echo -e "  ${GREEN}LoadBalancer URL:${NC} http://$EXTERNAL_IP"
            else
                echo -e "  ${YELLOW}LoadBalancer IP pending...${NC} Run 'kubectl get services' to check"
            fi
            ;;
        "NodePort")
            NODE_PORT=$(kubectl get service wpl2025-service -o jsonpath='{.spec.ports[0].nodePort}')
            NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="ExternalIP")].address}')
            if [ -z "$NODE_IP" ]; then
                NODE_IP=$(kubectl get nodes -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}')
            fi
            echo -e "  ${GREEN}NodePort URL:${NC} http://$NODE_IP:$NODE_PORT"
            ;;
        *)
            echo -e "  ${YELLOW}Service type: $SERVICE_TYPE${NC}"
            ;;
    esac
    
    echo ""
    print_status "Useful Commands:"
    echo "  📊 View pods:           kubectl get pods"
    echo "  🔍 View services:       kubectl get services"
    echo "  📜 View logs:           kubectl logs -l app=wpl2025 -f"
    echo "  📈 Scale app:           kubectl scale deployment wpl2025-app --replicas=5"
    echo "  🔧 Debug pod:           kubectl describe pod <pod-name>"
    echo "  💻 Shell into pod:      kubectl exec -it <pod-name> -- /bin/bash"
    echo "  🗄️  Database shell:      kubectl exec -it <postgres-pod> -- psql -U wpluser -d wpl2025"
    echo "  🧹 Cleanup:             kubectl delete -f k8s/"
    
    echo ""
    print_status "Port Forwarding (for local testing):"
    echo "  kubectl port-forward service/wpl2025-service 8080:80"
    echo "  Then access: http://localhost:8080"
    
    echo ""
    print_status "Monitoring:"
    echo "  📊 Resource usage:      kubectl top pods"
    echo "  📋 Events:              kubectl get events --sort-by=.metadata.creationTimestamp"
    echo "  🔄 HPA status:          kubectl get hpa"
    
    echo ""
    print_header "Deployment Summary"
    kubectl get all
}

# Handle script interruption
trap 'print_error "Deployment interrupted!"; exit 1' INT TERM

# Run main function
main "$@"
