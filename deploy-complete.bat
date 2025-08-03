@echo off
REM WPL2025 Complete Deployment Script for Windows
REM This script automates the entire deployment process

setlocal enabledelayedexpansion

echo.
echo ================================================
echo         WPL2025 Kubernetes Deployment
echo ================================================
echo.

REM Step 1: Prerequisites check
echo [STEP 1/8] Checking prerequisites...

kubectl version --client >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] kubectl is not installed. Please install kubectl first.
    pause
    exit /b 1
)

docker --version >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Docker is not installed. Please install Docker first.
    pause
    exit /b 1
)

kubectl cluster-info >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Cannot connect to Kubernetes cluster. Please check your kubeconfig.
    pause
    exit /b 1
)

if not exist "k8s" (
    echo [ERROR] k8s directory not found. Please run this script from the project root.
    pause
    exit /b 1
)

echo [SUCCESS] All prerequisites met!
echo.

REM Step 2: Build Docker image
echo [STEP 2/8] Building Docker image...
echo [INFO] Building WPL2025 Docker image...

docker build -t wpl2025:latest .
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Failed to build Docker image
    pause
    exit /b 1
)

echo [SUCCESS] Docker image built successfully!
docker images | findstr wpl2025
echo.

REM Step 3: Create namespace and config
echo [STEP 3/8] Creating namespace and configuration...
echo [INFO] Creating namespace and configuration...

kubectl apply -f k8s/namespace-config.yaml
timeout /t 2 >nul

echo [SUCCESS] Namespace and configuration created!
echo.

REM Step 4: Create secrets
echo [STEP 4/8] Creating secrets...
echo [INFO] Creating application secrets...

kubectl apply -f k8s/secrets.yaml

kubectl get secrets wpl2025-secrets postgres-secrets >nul 2>&1
if %ERRORLEVEL% equ 0 (
    echo [SUCCESS] Secrets created successfully!
) else (
    echo [WARNING] Some secrets may not have been created properly
)
echo.

REM Step 5: Deploy database
echo [STEP 5/8] Deploying PostgreSQL database...
echo [INFO] Deploying PostgreSQL database...

kubectl apply -f k8s/database.yaml

echo [INFO] Waiting for database to be ready (this may take a few minutes)...

REM Wait for PVC to be bound
kubectl wait --for=condition=Bound pvc/postgres-pvc --timeout=120s
if %ERRORLEVEL% neq 0 (
    echo [ERROR] PVC binding failed or timed out
    kubectl get pvc
    pause
    exit /b 1
)

REM Wait for database pod to be ready
kubectl wait --for=condition=ready pod -l app=postgres --timeout=300s
if %ERRORLEVEL% equ 0 (
    echo [SUCCESS] Database deployed and ready!
) else (
    echo [ERROR] Database deployment failed or timed out
    kubectl get pods -l app=postgres
    kubectl describe pod -l app=postgres
    pause
    exit /b 1
)
echo.

REM Step 6: Deploy application
echo [STEP 6/8] Deploying WPL2025 application...
echo [INFO] Deploying WPL2025 application...

kubectl apply -f k8s/deployment.yaml

echo [INFO] Waiting for application pods to be ready...

kubectl wait --for=condition=ready pod -l app=wpl2025 --timeout=300s
if %ERRORLEVEL% equ 0 (
    echo [SUCCESS] Application deployed and ready!
) else (
    echo [ERROR] Application deployment failed or timed out
    kubectl get pods -l app=wpl2025
    kubectl describe pod -l app=wpl2025
    pause
    exit /b 1
)
echo.

REM Step 7: Setup ingress
echo [STEP 7/8] Setting up ingress...
echo [INFO] Setting up ingress (optional)...

kubectl get ingressclass >nul 2>&1
if %ERRORLEVEL% equ 0 (
    kubectl apply -f k8s/ingress.yaml
    echo [SUCCESS] Ingress configured!
) else (
    echo [WARNING] No ingress controller found. Skipping ingress setup.
    echo [WARNING] You can access the application via NodePort or LoadBalancer service.
)
echo.

REM Step 8: Verify deployment
echo [STEP 8/8] Verifying deployment...
echo [INFO] Verifying deployment...

echo.
echo [INFO] Pods status:
kubectl get pods -o wide

echo.
echo [INFO] Services status:
kubectl get services

echo.
echo [INFO] Persistent volumes:
kubectl get pv,pvc

echo.
echo [SUCCESS] All pods status check completed!
echo.

REM Show access information
echo ================================================
echo        🎉 WPL2025 Deployment Completed!
echo ================================================
echo.
echo [INFO] Application Access Information:

REM Get service info
for /f "tokens=2" %%i in ('kubectl get service wpl2025-service -o jsonpath^="{.spec.type}"') do set SERVICE_TYPE=%%i

if "%SERVICE_TYPE%"=="LoadBalancer" (
    for /f "tokens=2" %%i in ('kubectl get service wpl2025-service -o jsonpath^="{.status.loadBalancer.ingress[0].ip}" 2^>nul') do set EXTERNAL_IP=%%i
    if defined EXTERNAL_IP (
        echo   LoadBalancer URL: http://!EXTERNAL_IP!
    ) else (
        echo   LoadBalancer IP pending... Run 'kubectl get services' to check
    )
) else if "%SERVICE_TYPE%"=="NodePort" (
    for /f "tokens=2" %%i in ('kubectl get service wpl2025-service -o jsonpath^="{.spec.ports[0].nodePort}"') do set NODE_PORT=%%i
    for /f "tokens=2" %%i in ('kubectl get nodes -o jsonpath^="{.items[0].status.addresses[?(@.type=="""InternalIP""")].address}"') do set NODE_IP=%%i
    echo   NodePort URL: http://!NODE_IP!:!NODE_PORT!
) else (
    echo   Service type: %SERVICE_TYPE%
)

echo.
echo [INFO] Useful Commands:
echo   📊 View pods:           kubectl get pods
echo   🔍 View services:       kubectl get services
echo   📜 View logs:           kubectl logs -l app=wpl2025 -f
echo   📈 Scale app:           kubectl scale deployment wpl2025-app --replicas=5
echo   🔧 Debug pod:           kubectl describe pod ^<pod-name^>
echo   💻 Shell into pod:      kubectl exec -it ^<pod-name^> -- /bin/bash
echo   🗄️  Database shell:      kubectl exec -it ^<postgres-pod^> -- psql -U wpluser -d wpl2025
echo   🧹 Cleanup:             kubectl delete -f k8s/

echo.
echo [INFO] Port Forwarding (for local testing):
echo   kubectl port-forward service/wpl2025-service 8080:80
echo   Then access: http://localhost:8080

echo.
echo [INFO] Monitoring:
echo   📊 Resource usage:      kubectl top pods
echo   📋 Events:              kubectl get events --sort-by=.metadata.creationTimestamp
echo   🔄 HPA status:          kubectl get hpa

echo.
echo ================================================
echo            Deployment Summary
echo ================================================
kubectl get all

echo.
echo Deployment completed successfully!
pause
