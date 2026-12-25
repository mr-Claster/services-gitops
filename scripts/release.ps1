#Requires -Version 5.1
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("service-a", "service-b")]
    [string]$Service,

    [Parameter(Mandatory = $true)]
    [ValidatePattern("^[0-9]+\.[0-9]+\.[0-9]+$")]
    [string]$Tag
)

$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
$WorkspaceRoot = Split-Path -Parent $RepoRoot
$ServiceDir = Join-Path $WorkspaceRoot $Service
$OverlayFile = Join-Path $RepoRoot "apps\$Service\overlays\local\kustomization.yaml"
$Image = "${Service}:${Tag}"

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw "Required command 'docker' was not found on PATH."
}
if (-not (Get-Command minikube -ErrorAction SilentlyContinue)) {
    throw "Required command 'minikube' was not found on PATH."
}
if (-not (Test-Path -LiteralPath $ServiceDir -PathType Container)) {
    throw "$Service was not found at '$ServiceDir'. Keep the three repos as sibling folders."
}
if (-not (Test-Path -LiteralPath $OverlayFile -PathType Leaf)) {
    throw "Overlay file not found: $OverlayFile"
}

$null = docker image inspect $Image 2>$null
if ($LASTEXITCODE -eq 0) {
    throw "Image $Image already exists. Choose a new tag. Existing tags are never rebuilt or reused."
}

$overlay = Get-Content -LiteralPath $OverlayFile -Raw
if ($overlay -match "newTag:\s*`"$([regex]::Escape($Tag))`"") {
    throw "Overlay already uses tag $Tag. Choose a new tag."
}

Write-Host "Building $Image from $ServiceDir"
docker build -t $Image $ServiceDir
if ($LASTEXITCODE -ne 0) {
    throw "Docker build failed for $Image"
}

Write-Host "Loading $Image into minikube"
minikube image load $Image --overwrite=false
if ($LASTEXITCODE -ne 0) {
    throw "minikube image load failed for $Image"
}

$updated = [regex]::Replace($overlay, 'newTag:\s*"[^"]+"', "newTag: `"$Tag`"")
if ($updated -eq $overlay) {
    throw "Could not find newTag in $OverlayFile"
}
Set-Content -LiteralPath $OverlayFile -Value ($updated.TrimEnd() + [Environment]::NewLine)

Write-Host ""
Write-Host "Built and loaded $Image"
Write-Host "Updated $OverlayFile to tag $Tag"
Write-Host "Review the Git change, then commit and push services-gitops."
Write-Host "ArgoCD will deploy the new tag after the push."
Write-Host ""
git -C $RepoRoot diff -- $OverlayFile
