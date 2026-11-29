
$ErrorActionPreference = "Stop"

$ProjectRoot = Split-Path -Parent $PSScriptRoot
Set-Location $ProjectRoot

Write-Host "====================================="
Write-Host " Starting Rancher Installation"
Write-Host "====================================="

# =====================================
# Check prerequisites
# =====================================

foreach ($tool in @("kubectl", "helm", "docker")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "$tool is not installed or not available in PATH."
    }
}

# =====================================
# Verify Kubernetes context
# =====================================

$Context = kubectl config current-context

if ($LASTEXITCODE -ne 0) {
    throw "Could not read the current Kubernetes context."
}

if ($Context -ne "docker-desktop") {
    throw "Expected docker-desktop context. Current context: $Context"
}

# =====================================
# Verify Kubernetes cluster
# =====================================

kubectl cluster-info

if ($LASTEXITCODE -ne 0) {
    throw "Kubernetes is not available. Start Kubernetes in Docker Desktop."
}

# =====================================
# Add Helm repositories
# =====================================

Write-Host "`nAdding Helm repositories..."

helm repo add jetstack https://charts.jetstack.io --force-update
helm repo add traefik https://traefik.github.io/charts --force-update
helm repo add rancher-stable https://releases.rancher.com/server-charts/stable --force-update

helm repo update

if ($LASTEXITCODE -ne 0) {
    throw "Failed to update Helm repositories."
}

# =====================================
# Create namespaces
# =====================================

Write-Host "`nCreating namespaces..."

foreach ($namespace in @("cert-manager", "traefik", "cattle-system")) {

    kubectl create namespace $namespace --dry-run=client -o yaml |
        kubectl apply -f -

    if ($LASTEXITCODE -ne 0) {
        throw "Could not create namespace $namespace."
    }
}

# =====================================
# Install cert-manager
# =====================================

Write-Host "`nInstalling cert-manager..."

$CertManagerArgs = @(
    "upgrade"
    "--install"
    "cert-manager"
    "jetstack/cert-manager"
    "--namespace"
    "cert-manager"
    "--version"
    "v1.17.2"
    "--values"
    ".\helm\cert-manager-values.yaml"
    "--wait"
    "--timeout"
    "10m"
)

helm @CertManagerArgs

if ($LASTEXITCODE -ne 0) {
    throw "cert-manager installation failed."
}

Write-Host "`nWaiting for cert-manager..."

kubectl rollout status deployment/cert-manager `
    -n cert-manager `
    --timeout=300s

kubectl rollout status deployment/cert-manager-webhook `
    -n cert-manager `
    --timeout=300s

kubectl rollout status deployment/cert-manager-cainjector `
    -n cert-manager `
    --timeout=300s

if ($LASTEXITCODE -ne 0) {
    throw "cert-manager is not ready."
}

# =====================================
# Install Traefik
# =====================================

Write-Host "`nInstalling Traefik..."

$TraefikArgs = @(
    "upgrade"
    "--install"
    "traefik"
    "traefik/traefik"
    "--namespace"
    "traefik"
    "--version"
    "34.4.1"
    "--values"
    ".\helm\traefik-values.yaml"
    "--wait"
    "--timeout"
    "10m"
)

helm @TraefikArgs

if ($LASTEXITCODE -ne 0) {
    throw "Traefik installation failed."
}

Write-Host "`nWaiting for Traefik..."

kubectl rollout status deployment/traefik `
    -n traefik `
    --timeout=300s

if ($LASTEXITCODE -ne 0) {
    throw "Traefik is not ready."
}

# =====================================
# Create Rancher TLS certificate
# =====================================

Write-Host "`nCreating Rancher TLS certificate..."

kubectl apply -f .\k8s\rancher-certificate.yaml

if ($LASTEXITCODE -ne 0) {
    throw "Could not apply Rancher certificate resources."
}

# =====================================
# Wait for TLS secret
# =====================================

Write-Host "`nWaiting for TLS secret..."

$SecretReady = $false

for ($i = 0; $i -lt 60; $i++) {

    kubectl get secret tls-rancher-ingress `
        -n cattle-system *> $null

    if ($LASTEXITCODE -eq 0) {
        $SecretReady = $true
        break
    }

    Start-Sleep -Seconds 5
}

if (-not $SecretReady) {

    kubectl describe certificate rancher-ingress `
        -n cattle-system

    throw "TLS secret was not created. Check cert-manager and the Certificate resource."
}

Write-Host "TLS secret is ready."

# =====================================
# Rancher bootstrap password
# =====================================

if ([string]::IsNullOrWhiteSpace($env:RANCHER_BOOTSTRAP_PASSWORD)) {

    $SecurePassword = Read-Host `
        "Enter Rancher bootstrap password" `
        -AsSecureString

    $env:RANCHER_BOOTSTRAP_PASSWORD = `
        [System.Net.NetworkCredential]::new(
            "",
            $SecurePassword
        ).Password
}

# =====================================
# Detect Rancher chart version
# =====================================

$RancherChartVersion = $env:RANCHER_CHART_VERSION

if ([string]::IsNullOrWhiteSpace($RancherChartVersion)) {

    Write-Host "`nDetecting Rancher chart version..."

    $ChartInfo = helm search repo rancher-stable/rancher -o json |
        ConvertFrom-Json |
        Select-Object -First 1

    if (-not $ChartInfo) {
        throw "Could not find Rancher chart in rancher-stable repository."
    }

    $RancherChartVersion = $ChartInfo.version
}

if ([string]::IsNullOrWhiteSpace($RancherChartVersion)) {
    throw "Rancher chart version could not be determined."
}

Write-Host "`nRancher chart version: $RancherChartVersion"

# =====================================
# Install / Upgrade Rancher
# =====================================

Write-Host "`nInstalling/upgrading Rancher..."

$RancherHelmArgs = @(
    "upgrade"
    "--install"
    "rancher"
    "rancher-stable/rancher"
    "--namespace"
    "cattle-system"
    "--version"
    "$RancherChartVersion"
    "--values"
    ".\helm\rancher-values.yaml"
    "--set-string"
    "bootstrapPassword=$env:RANCHER_BOOTSTRAP_PASSWORD"
    "--wait"
    "--timeout"
    "15m"
)

helm @RancherHelmArgs

if ($LASTEXITCODE -ne 0) {
    throw "Rancher installation failed."
}

# =====================================
# Wait for Rancher deployment
# =====================================

Write-Host "`nWaiting for Rancher deployment..."

kubectl rollout status deployment/rancher `
    -n cattle-system `
    --timeout=600s

if ($LASTEXITCODE -ne 0) {
    throw "Rancher deployment is not ready."
}

# =====================================
# Apply Rancher Ingress
# =====================================

Write-Host "`nApplying Rancher Ingress..."

kubectl apply -f .\k8s\rancher-ingress.yaml

if ($LASTEXITCODE -ne 0) {
    throw "Could not apply Rancher Ingress."
}

# =====================================
# Display Kubernetes resources
# =====================================

Write-Host "`n====================================="
Write-Host " Checking Kubernetes Resources"
Write-Host "====================================="

kubectl get pods -n cert-manager
kubectl get pods -n traefik
kubectl get pods -n cattle-system
kubectl get ingress -n cattle-system
kubectl get svc -n traefik

# =====================================
# Port forward Traefik HTTPS
# =====================================

Write-Host "`nChecking port-forward..."

$Forward = Get-NetTCPConnection `
    -LocalPort 8443 `
    -State Listen `
    -ErrorAction SilentlyContinue

if (-not $Forward) {

    Write-Host "Starting Traefik port-forward..."

    Start-Process -FilePath "kubectl" -ArgumentList @(
        "port-forward"
        "-n"
        "traefik"
        "svc/traefik"
        "8443:443"
    )

    Start-Sleep -Seconds 3

}
else {

    Write-Host "Port 8443 is already listening."
}

# =====================================
# Installation completed
# =====================================

Write-Host ""
Write-Host "====================================="
Write-Host " Rancher Installation Completed!"
Write-Host "====================================="

Write-Host ""
Write-Host "URL       : https://rancher.localhost:8443"
Write-Host "Namespace : cattle-system"
Write-Host "Ingress   : Traefik"
Write-Host "TLS       : Self-signed certificate"
Write-Host ""
Write-Host "Keep the kubectl port-forward process running."
Write-Host "Browser certificate warning is expected."
