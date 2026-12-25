#Requires -Version 5.1
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$WorkspaceRoot = Split-Path -Parent $RepoRoot
$ServiceADir = Join-Path $WorkspaceRoot "service-a"
$ServiceBDir = Join-Path $WorkspaceRoot "service-b"
$ImageTag = "1.0.0"
$ArgoCdVersion = "v3.6.7"
$ArgoCdInstallUrl = "https://raw.githubusercontent.com/argoproj/argo-cd/$ArgoCdVersion/manifests/install.yaml"

function Assert-Command {
    param([Parameter(Mandatory = $true)][string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command '$Name' was not found on PATH."
    }
}

function Assert-Directory {
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string]$Label)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "$Label was not found at '$Path'. Clone service-a, service-b, and services-gitops as sibling folders."
    }
}

function Test-DockerImage {
    param([Parameter(Mandatory = $true)][string]$Image)
    $null = docker image inspect $Image 2>$null
    return ($LASTEXITCODE -eq 0)
}

function Test-MinikubeImage {
    param([Parameter(Mandatory = $true)][string]$Image)
    $images = minikube image ls
    return [bool]($images | Select-String -SimpleMatch $Image)
}

function Ensure-Image {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Context
    )
    $image = "${Name}:${ImageTag}"
    if (Test-DockerImage $image) {
        Write-Host "Host image $image already exists. Skipping rebuild to keep the tag immutable."
    }
    else {
        Write-Host "Building $image from $Context"
        docker build -t $image $Context
        if ($LASTEXITCODE -ne 0) {
            throw "Docker build failed for $image"
        }
    }

    if (Test-MinikubeImage $image) {
        Write-Host "minikube already has $image. Skipping load."
    }
    else {
        Write-Host "Loading $image into minikube"
        minikube image load $image --overwrite=false
        if ($LASTEXITCODE -ne 0) {
            throw "minikube image load failed for $image"
        }
    }
}

function Wait-ArgoApplication {
    param([Parameter(Mandatory = $true)][string]$Name)
    $deadline = (Get-Date).AddMinutes(8)
    do {
        $sync = kubectl -n argocd get application $Name -o jsonpath="{.status.sync.status}" 2>$null
        $health = kubectl -n argocd get application $Name -o jsonpath="{.status.health.status}" 2>$null
        if ($sync -eq "Synced" -and $health -eq "Healthy") {
            Write-Host "$Name is Synced/Healthy"
            return
        }
        Write-Host "Waiting for $Name (sync=$sync health=$health)"
        Start-Sleep -Seconds 5
    } while ((Get-Date) -lt $deadline)

    throw "Timed out waiting for ArgoCD application '$Name' to become Synced/Healthy. Confirm services-gitops is pushed to GitHub main."
}

Assert-Command docker
Assert-Command minikube
Assert-Command kubectl
Assert-Command git
Assert-Directory $ServiceADir "service-a"
Assert-Directory $ServiceBDir "service-b"

$profileJson = minikube profile list -o json | ConvertFrom-Json
$existingProfile = @($profileJson.valid) | Where-Object { $_.Name -eq "minikube" }
if ($existingProfile) {
    Write-Host "Starting the existing minikube profile"
    minikube start --driver=docker
}
else {
    Write-Host "Creating minikube with the Docker driver, 4 GB RAM, and 2 CPUs"
    minikube start --driver=docker --memory=4096 --cpus=2
}
if ($LASTEXITCODE -ne 0) {
    throw "minikube start failed"
}

Ensure-Image -Name "service-b" -Context $ServiceBDir
Ensure-Image -Name "service-a" -Context $ServiceADir

Write-Host "Installing ArgoCD $ArgoCdVersion"
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
if ($LASTEXITCODE -ne 0) {
    throw "Failed to create the argocd namespace"
}

if ($env:GITHUB_TOKEN) {
    Write-Host "GITHUB_TOKEN is set. Creating an ArgoCD repository secret for private GitHub access."
    $repoSecret = @"
apiVersion: v1
kind: Secret
metadata:
  name: services-gitops-repo
  namespace: argocd
  labels:
    argocd.argoproj.io/secret-type: repository
stringData:
  type: git
  url: https://github.com/mr-Claster/services-gitops.git
  username: git
  password: $($env:GITHUB_TOKEN)
"@
    $repoSecret | kubectl apply -f -
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to create the ArgoCD repository secret"
    }
}
else {
    Write-Host "No GITHUB_TOKEN set. Using public GitHub access."
}

kubectl apply -n argocd --server-side --force-conflicts -f $ArgoCdInstallUrl
if ($LASTEXITCODE -ne 0) {
    throw "ArgoCD install failed"
}

kubectl -n argocd rollout status deployment/argocd-server --timeout=300s
kubectl -n argocd rollout status deployment/argocd-repo-server --timeout=300s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

Write-Host "Applying the ArgoCD root Application. Child apps then sync from GitHub."
kubectl apply -f (Join-Path $RepoRoot "argocd\root.yaml")
if ($LASTEXITCODE -ne 0) {
    throw "Failed to apply argocd/root.yaml"
}

Wait-ArgoApplication "services-root"
Wait-ArgoApplication "service-b"
Wait-ArgoApplication "service-a"

Write-Host ""
Write-Host "Cluster is ready."
Write-Host "Open Service A with:"
Write-Host "  kubectl port-forward svc/service-a 8080:8080"
Write-Host "  http://localhost:8080/api/combined"
Write-Host "Open ArgoCD with:"
Write-Host "  kubectl -n argocd port-forward svc/argocd-server 8081:443"
Write-Host "  https://localhost:8081"
Write-Host "Initial ArgoCD admin password:"
Write-Host "  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=`"{.data.password}`""
Write-Host "  then decode the base64 value"
