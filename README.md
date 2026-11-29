# Rancher on Docker Desktop Kubernetes

This package contains Rancher installation/configuration files and a PowerShell script for deploying development applications to Kubernetes.

The Timer application folder and its Kubernetes YAML files are intentionally excluded. You can add your existing `TimeLoggerApp` folder and deployment YAML files later.

## Folder structure

```text
rancher-setup/
│
├── deployment/
│   ├── run-rancher.ps1
│   ├── deploy-development.ps1
│   └── README-run-rancher.txt
│
├── helm/
│   ├── cert-manager-values.yaml
│   ├── traefik-values.yaml
│   └── rancher-values.yaml
│
├── k8s/
│   ├── rancher-certificate.yaml
│   └── rancher-ingress.yaml
│
├── development/
│   └── timer.yaml                 # Add your application YAML files here
│
├── TimeLoggerApp/                 # Add your existing Timer application
│   ├── TimeLoggerApp.csproj
│   ├── Program.cs
│   └── Dockerfile
│
└── README.md
```

## Prerequisites

- Docker Desktop with Kubernetes enabled
- kubectl
- Helm 3
- PowerShell
- .NET 8 SDK (for building the Timer application)
- Kubernetes context named `docker-desktop`

Check your environment:

```powershell
kubectl config current-context
kubectl get nodes
helm version
docker version
```

## 1. Rancher installation

### Before the first run

This setup pins:

- cert-manager chart v1.17.2
- Traefik chart v34.4.1

The Rancher chart version is intentionally not hard-coded because it must match your Kubernetes version.

For a fresh installation, check Rancher's compatibility matrix and set a compatible version:

```powershell
$env:RANCHER_CHART_VERSION = "YOUR_COMPATIBLE_CHART_VERSION"
```

For an existing Rancher release, the script tries to reuse the installed chart version automatically.

If you already have a working installation, inspect it before running:

```powershell
helm list -A
helm repo list
kubectl get ingress -A
```

### Run Rancher installation

From the project root:

```powershell
.\deployment\run-rancher.ps1
```

The script:

1. Checks Docker Desktop Kubernetes and required commands.
2. Adds/updates Helm repositories.
3. Installs cert-manager and Traefik.
4. Creates a self-signed TLS certificate for `rancher.localhost`.
5. Installs/upgrades Rancher with its chart-managed Ingress disabled.
6. Applies the standalone Rancher Ingress YAML.
7. Starts kubectl port-forward in a separate process.

Open:

```text
https://rancher.localhost:8443
```

The browser will warn about the self-signed certificate. This is expected for this local development setup.

Keep the port-forward process running while using the dashboard.

### Rancher bootstrap password

If you did not supply `RANCHER_BOOTSTRAP_PASSWORD`, the script prompts for it.

To retrieve the bootstrap password stored by Rancher:

```powershell
kubectl get secret bootstrap-secret -n cattle-system -o jsonpath="{.data.bootstrapPassword}" |
  ForEach-Object {
    [System.Text.Encoding]::UTF8.GetString(
      [System.Convert]::FromBase64String($_)
    )
  }
```

Do not commit Rancher passwords or API tokens to Git.

## 2. Development application deployment

The `deploy-development.ps1` script builds the Docker image and deploys Kubernetes resources from the `development` folder.

### Required folders

Create the development folder if it does not exist:

```powershell
New-Item -ItemType Directory -Force -Path ".\development"
```

Add your existing Timer application folder:

```text
TimeLoggerApp/
    Program.cs
    TimeLoggerApp.csproj
    Dockerfile
```

Add your Kubernetes YAML files inside:

```text
development/
    timer.yaml
```

You can add more application YAML files to this folder later. The script applies all YAML files in the folder.

### Run development deployment

From the project root:

```powershell
.\deployment\deploy-development.ps1
```

The script:

1. Checks Docker and kubectl availability.
2. Checks whether Kubernetes is running.
3. Builds the Docker image using the Timer application's Dockerfile.
4. Tags the image as `timelogger:1.0`.
5. Applies all YAML files from the `development` folder.
6. Displays the Kubernetes pods.

### Verify deployment

Check the pods:

```powershell
kubectl get pods -A
```

Check the Timer namespace:

```powershell
kubectl get pods -n timer
```

View Timer application logs:

```powershell
kubectl logs -f deployment/timer-deployment -n timer
```

You can also view the deployed workload and logs through the Rancher dashboard.

### Important: Local Docker image

The development script builds:

```text
timelogger:1.0
```

The Timer YAML should use:

```yaml
image: timelogger:1.0
imagePullPolicy: Never
```

This works with Docker Desktop Kubernetes because the image is available locally.

For Azure AKS, push the image to Azure Container Registry (ACR) and update the YAML to use the ACR image address. AKS cannot directly use your local Docker Desktop image.

## 3. Useful Kubernetes commands

### Cluster information

```powershell
kubectl cluster-info
kubectl get nodes
kubectl config current-context
```

### Pods and deployments

```powershell
kubectl get pods -A
kubectl get deployments -A
kubectl get services -A
```

### Application logs

```powershell
kubectl logs -f deployment/timer-deployment -n timer
```

### Rancher resources

```powershell
kubectl get pods -n cattle-system
kubectl get ingress -A
kubectl get svc -A
helm list -A
```

## 4. Start Rancher dashboard again

If the port-forward process is stopped, run:

```powershell
kubectl port-forward -n traefik svc/traefik 8443:443
```

Open:

```text
https://rancher.localhost:8443
```

## Important notes

- Ingress routes traffic inside Kubernetes. Port-forward exposes the Traefik service to your local Windows browser.
- Do not enable Rancher's chart-managed Ingress while also applying the standalone `k8s/rancher-ingress.yaml`.
- The self-signed certificate is intended for local development, not production.
- Keep passwords and API tokens out of YAML files and source control.
- The local Docker image configuration is only for Docker Desktop Kubernetes. Azure AKS requires an accessible container registry such as ACR.
- The `TimeLoggerApp` folder and application YAML files must be added separately.