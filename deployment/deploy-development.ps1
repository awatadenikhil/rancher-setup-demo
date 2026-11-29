$ErrorActionPreference = "Stop"

Write-Host "======================================"
Write-Host " Starting Development Deployment"
Write-Host "======================================"

# 1. Docker image details
$Dockerfile = "E:\kube\rancher-setup\TimeLoggerApp\Dockerfile"
$DockerContext = "E:\kube\rancher-setup\TimeLoggerApp"
$ImageName = "timelogger:1.0"

# 2. Kubernetes YAML folder
$DevelopmentFolder = "E:\kube\rancher-setup\development"

# 3. Check Docker
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Docker is not installed."
}

# 4. Check kubectl
if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    throw "kubectl is not installed."
}

# 5. Check Kubernetes
kubectl cluster-info

if ($LASTEXITCODE -ne 0) {
    throw "Kubernetes cluster is not running."
}

# 6. Build Docker image
Write-Host "`nBuilding Docker image..."

docker build `
    -t $ImageName `
    -f $Dockerfile `
    $DockerContext

if ($LASTEXITCODE -ne 0) {
    throw "Docker image build failed."
}

Write-Host "`nDocker image built successfully: $ImageName"

# 7. Apply development YAML files
Write-Host "`nApplying Kubernetes YAML files..."

kubectl apply -f $DevelopmentFolder

if ($LASTEXITCODE -ne 0) {
    throw "Kubernetes deployment failed."
}

# 8. Check deployment
Write-Host "`nChecking Pods..."

kubectl get pods -A

Write-Host "`n======================================"
Write-Host " Development Deployment Completed"
Write-Host "======================================"