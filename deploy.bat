@echo off
REM WPL2025 Kubernetes Deployment Script for Windows
REM This script sets up the entire WPL2025 application on Kubernetes

echo 🚀 Starting WPL2025 Kubernetes Deployment...

REM Check if kubectl is installed
kubectl version --client >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] kubectl is not installed. Please install kubectl first.
    exit /b 1
)

REM Check if Docker is installed
docker --version >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Docker is not installed. Please install Docker first.
    exit /b 1
)

REM Check if cluster is accessible
kubectl cluster-info >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Cannot connect to Kubernetes cluster. Please check your kubeconfig.
    exit /b 1
)

echo [SUCCESS] Prerequisites check passed!

REM Build Docker image
echo [INFO] Building Docker image...
docker build -t wpl2025:latest .
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Failed to build Docker image
    exit /b 1
)
echo [SUCCESS] Docker image built successfully!

REM Create namespace
echo [INFO] Creating namespace and configmap...
kubectl apply -f k8s/namespace-config.yaml

REM Create secrets
echo [INFO] Creating secrets...
kubectl apply -f k8s/secrets.yaml

REM Deploy database
echo [INFO] Deploying PostgreSQL database...
kubectl apply -f k8s/database.yaml

REM Wait for database to be ready
echo [INFO] Waiting for database to be ready...
kubectl wait --for=condition=ready pod -l app=postgres --timeout=300s

REM Deploy application
echo [INFO] Deploying WPL2025 application...
kubectl apply -f k8s/deployment.yaml

REM Wait for application to be ready
echo [INFO] Waiting for application to be ready...
kubectl wait --for=condition=ready pod -l app=wpl2025 --timeout=300s

REM Create ingress (optional)
echo [INFO] Creating ingress...
kubectl apply -f k8s/ingress.yaml

REM Get service information
echo [INFO] Getting service information...
kubectl get services

echo [SUCCESS] 🎉 WPL2025 deployment completed successfully!
echo [INFO] Application is accessible via the LoadBalancer service.
echo [INFO] Run 'kubectl get services' to get the external IP address.
echo [INFO] Run 'kubectl get pods' to check pod status.
echo [INFO] Run 'kubectl logs -l app=wpl2025' to view application logs.

echo.
echo 📋 Useful commands:
echo   View pods: kubectl get pods
echo   View services: kubectl get services
echo   View logs: kubectl logs -l app=wpl2025
echo   Scale app: kubectl scale deployment wpl2025-app --replicas=5
echo   Delete deployment: kubectl delete -f k8s/

pause
