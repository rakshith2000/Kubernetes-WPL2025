# WPL2025 Kubernetes Troubleshooting Guide

## Common Issues and Solutions

### 1. Pod Issues

#### Pods Stuck in Pending State
```bash
# Check pod details
kubectl describe pod <pod-name>

# Common causes and solutions:
# - Insufficient resources: Check node resources
kubectl top nodes

# - Image pull issues: Verify image exists
docker images | grep wpl2025

# - PVC issues: Check persistent volume claims
kubectl get pv,pvc
```

#### Pods Crashing (CrashLoopBackOff)
```bash
# Check pod logs
kubectl logs <pod-name> --previous

# Check events
kubectl get events --sort-by=.metadata.creationTimestamp

# Common solutions:
# - Fix application configuration
# - Check database connectivity
# - Verify secrets are correctly set
```

#### Image Pull Errors
```bash
# Verify image exists on all nodes
kubectl get nodes
# SSH to each node and check:
docker images | grep wpl2025

# Solutions:
# - Rebuild and distribute image to all nodes
# - Use imagePullPolicy: Never for local images
# - Set up image registry
```

### 2. Database Issues

#### PostgreSQL Pod Not Starting
```bash
# Check PostgreSQL logs
kubectl logs <postgres-pod-name>

# Check persistent volume
kubectl describe pv postgres-pv
kubectl describe pvc postgres-pvc

# Common solutions:
# - Ensure /data/postgres directory exists on nodes
sudo mkdir -p /data/postgres
sudo chmod 777 /data/postgres

# - Check PostgreSQL configuration
kubectl describe pod <postgres-pod-name>
```

#### Database Connection Issues
```bash
# Test connectivity from app pod
kubectl exec -it <app-pod-name> -- nc -zv postgres-service 5432

# Check service endpoints
kubectl get endpoints postgres-service

# Verify secrets
kubectl get secret postgres-secrets -o yaml
kubectl get secret wpl2025-secrets -o yaml

# Decode secrets to verify
kubectl get secret postgres-secrets -o jsonpath='{.data.username}' | base64 -d
kubectl get secret postgres-secrets -o jsonpath='{.data.password}' | base64 -d
```

### 3. Service and Networking Issues

#### Service Not Accessible
```bash
# Check service configuration
kubectl get services wpl2025-service -o yaml

# Verify endpoints
kubectl get endpoints wpl2025-service

# Check pod labels match service selector
kubectl get pods --show-labels
kubectl describe service wpl2025-service
```

#### Ingress Issues
```bash
# Check ingress controller
kubectl get ingressclass
kubectl get pods -n ingress-nginx  # or your ingress namespace

# Check ingress configuration
kubectl describe ingress wpl2025-ingress

# Test without ingress using port-forward
kubectl port-forward service/wpl2025-service 8080:80
```

### 4. Resource Issues

#### Insufficient Resources
```bash
# Check node resources
kubectl top nodes
kubectl describe nodes

# Check pod resource usage
kubectl top pods

# Solutions:
# - Reduce resource requests/limits
# - Add more nodes
# - Scale down replicas
kubectl scale deployment wpl2025-app --replicas=2
```

#### Storage Issues
```bash
# Check persistent volumes
kubectl get pv,pvc
kubectl describe pv postgres-pv

# Check node storage
df -h  # Run on each node

# Solutions for hostPath storage:
# - Ensure directory exists: sudo mkdir -p /data/postgres
# - Set permissions: sudo chmod 777 /data/postgres
# - Clean up old data if needed
```

### 5. Application-Specific Issues

#### Flask Application Errors
```bash
# Check application logs
kubectl logs -l app=wpl2025 --tail=100

# Common issues:
# - Database connection string incorrect
# - Missing environment variables
# - Python dependencies missing

# Debug by accessing pod shell
kubectl exec -it <app-pod-name> -- /bin/bash
# Inside pod:
python -c "import psycopg2; print('psycopg2 works')"
env | grep DATABASE_URL
```

#### Selenium/Chrome Issues
```bash
# Check if Chrome is installed in container
kubectl exec -it <app-pod-name> -- google-chrome --version

# If Chrome issues persist, modify Dockerfile:
# Add: --no-sandbox --disable-dev-shm-usage flags to Chrome options
```

### 6. Debugging Commands Reference

#### Pod Debugging
```bash
# Get detailed pod information
kubectl describe pod <pod-name>

# View pod logs (current)
kubectl logs <pod-name>

# View pod logs (previous container)
kubectl logs <pod-name> --previous

# Follow logs in real-time
kubectl logs -f <pod-name>

# Execute commands in pod
kubectl exec -it <pod-name> -- /bin/bash

# Copy files from pod
kubectl cp <pod-name>:/path/to/file ./local-file

# Copy files to pod
kubectl cp ./local-file <pod-name>:/path/to/file
```

#### Service Debugging
```bash
# Test service DNS resolution
kubectl exec -it <pod-name> -- nslookup postgres-service

# Test port connectivity
kubectl exec -it <pod-name> -- nc -zv postgres-service 5432

# Check service endpoints
kubectl get endpoints <service-name>

# Describe service for issues
kubectl describe service <service-name>
```

#### Network Debugging
```bash
# Check pod network
kubectl exec -it <pod-name> -- ip addr show

# Test external connectivity
kubectl exec -it <pod-name> -- ping 8.8.8.8

# Check DNS
kubectl exec -it <pod-name> -- cat /etc/resolv.conf
```

### 7. Performance Issues

#### Slow Application Response
```bash
# Check resource usage
kubectl top pods
kubectl top nodes

# Check if HPA is working
kubectl get hpa
kubectl describe hpa wpl2025-hpa

# Scale manually if needed
kubectl scale deployment wpl2025-app --replicas=5
```

#### Database Performance
```bash
# Connect to PostgreSQL and check
kubectl exec -it <postgres-pod> -- psql -U wpluser -d wpl2025

# Inside PostgreSQL:
-- Check database size
SELECT pg_size_pretty(pg_database_size('wpl2025'));

-- Check active connections
SELECT count(*) FROM pg_stat_activity;

-- Check slow queries
SELECT query, mean_time, calls FROM pg_stat_statements ORDER BY mean_time DESC LIMIT 10;
```

### 8. Recovery Procedures

#### Complete Application Restart
```bash
# Restart all application pods
kubectl rollout restart deployment wpl2025-app

# Restart database
kubectl rollout restart deployment postgres-db

# Wait for rollout to complete
kubectl rollout status deployment wpl2025-app
kubectl rollout status deployment postgres-db
```

#### Database Recovery
```bash
# If database is corrupted, restore from backup
kubectl exec -it <postgres-pod> -- psql -U wpluser -d wpl2025 < backup.sql

# Or recreate database (WARNING: This will delete all data)
kubectl delete -f k8s/database.yaml
kubectl apply -f k8s/database.yaml
```

#### Complete Cleanup and Redeploy
```bash
# Delete everything
kubectl delete -f k8s/

# Clean up persistent volumes if needed
kubectl delete pv postgres-pv

# Remove data directories on nodes (if using hostPath)
sudo rm -rf /data/postgres

# Redeploy from scratch
./deploy-complete.sh  # or deploy-complete.bat on Windows
```

### 9. Monitoring Commands

#### Continuous Monitoring
```bash
# Watch pods
watch kubectl get pods

# Watch services
watch kubectl get services

# Watch events
watch "kubectl get events --sort-by=.metadata.creationTimestamp | tail -10"

# Monitor logs
kubectl logs -l app=wpl2025 -f
```

#### Resource Monitoring
```bash
# Check resource usage every 5 seconds
watch -n 5 kubectl top pods

# Check node status
watch kubectl get nodes

# Check HPA status
watch kubectl get hpa
```

### 10. Backup and Recovery

#### Database Backup
```bash
# Create backup
kubectl exec <postgres-pod> -- pg_dump -U wpluser wpl2025 > backup-$(date +%Y%m%d).sql

# Restore backup
kubectl exec -i <postgres-pod> -- psql -U wpluser -d wpl2025 < backup-$(date +%Y%m%d).sql
```

#### Configuration Backup
```bash
# Export current configuration
kubectl get all -o yaml > cluster-backup.yaml
kubectl get secrets -o yaml > secrets-backup.yaml
kubectl get configmaps -o yaml > configmaps-backup.yaml
```

This troubleshooting guide should help you diagnose and resolve most common issues with your WPL2025 Kubernetes deployment.
