#Requires -Version 5.1
$ErrorActionPreference = "Stop"

if (-not (Get-Command minikube -ErrorAction SilentlyContinue)) {
    throw "Required command 'minikube' was not found on PATH."
}

Write-Host "Deleting the local minikube cluster"
minikube delete
if ($LASTEXITCODE -ne 0) {
    throw "minikube delete failed"
}

Write-Host "Local cluster removed. Docker images on the host are left in place."
