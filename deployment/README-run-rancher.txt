Run this script from the project root:

    .\deployment\run-rancher.ps1

For an existing Rancher Helm release, the script attempts to reuse its chart version.
For a fresh installation, set the chart version first, after checking compatibility
with your Kubernetes version:

    $env:RANCHER_CHART_VERSION = "YOUR_COMPATIBLE_CHART_VERSION"

The script expects Docker Desktop Kubernetes context "docker-desktop".
It installs cert-manager v1.17.2 and Traefik chart 34.4.1, then Rancher.

The port-forward is started in a separate process:
    kubectl port-forward -n traefik svc/traefik 8443:443

Open:
    https://rancher.localhost:8443

The local self-signed TLS certificate causes a browser trust warning.
