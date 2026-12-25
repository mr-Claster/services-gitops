# services-gitops

This repository is the local GitOps control plane for two Quarkus services:

- [service-a](https://github.com/mr-Claster/service-a) calls Service B and returns a combined result
- [service-b](https://github.com/mr-Claster/service-b) returns the downstream message

Java code and Dockerfiles stay in those service repos. This repo stores what should run in Kubernetes: manifests, image tags, ArgoCD Applications, and the start/stop scripts.

GitHub is the remote Git host. The cluster, images, and ArgoCD all run on your machine.

## What GitOps means here

1. You build a container image with a new tag, for example `service-a:1.0.1`.
2. You load that image into minikube.
3. You change the tag in this Git repo and push.
4. ArgoCD sees the Git change and updates Kubernetes.

The normal deploy path is a Git commit. `kubectl apply` is used only once, to install ArgoCD and point it at this repo.

## Prerequisites

- Docker Desktop, running
- minikube
- kubectl
- Git
- PowerShell
- Sibling clones of `service-a` and `service-b`

JDK 25 is needed only if you run the Java apps outside Docker. The bootstrap images build inside Docker.

Clone the three repos next to each other:

```text
Desktop/
  service-a/
  service-b/
  services-gitops/
```

```powershell
cd $HOME\Desktop
git clone https://github.com/mr-Claster/service-a.git
git clone https://github.com/mr-Claster/service-b.git
git clone https://github.com/mr-Claster/services-gitops.git
```

This GitOps repo must already be pushed to GitHub `main`. ArgoCD reads GitHub, not your uncommitted local files.

## Start the environment

From `services-gitops`:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\up.ps1
```

The script:

1. Checks Docker, minikube, kubectl, and Git
2. Starts minikube. A new cluster is created with 4 GB RAM; an existing profile keeps its current size
3. Builds `service-a:1.0.0` and `service-b:1.0.0` if those tags do not already exist
4. Loads the images into minikube
5. Installs ArgoCD `v3.6.7`
6. Applies `argocd/root.yaml`
7. Waits until both services are Synced and Healthy

If a repository is private, set a GitHub token first. Never commit the token:

```powershell
$env:GITHUB_TOKEN = "<token>"
powershell -ExecutionPolicy Bypass -File .\scripts\up.ps1
```

## Verify

Port-forward Service A:

```powershell
kubectl port-forward svc/service-a 8080:8080
```

Then open:

```text
http://localhost:8080/api/combined
http://localhost:8080/q/health/ready
```

A successful combined call looks like:

```json
{
  "service": "service-a",
  "message": "ping",
  "downstream": {
    "service": "service-b",
    "message": "pong",
    "correlationId": "..."
  },
  "correlationId": "..."
}
```

Optional correlation ID:

```powershell
curl -H "X-Correlation-ID: demo-123" http://localhost:8080/api/combined
```

The same ID should appear in both service logs:

```powershell
kubectl logs deploy/service-a
kubectl logs deploy/service-b
```

ArgoCD UI:

```powershell
kubectl -n argocd port-forward svc/argocd-server 8081:443
```

Open `https://localhost:8081`. Username is `admin`. Read the initial password from the cluster secret and decode it from base64.

Both Applications should show Healthy and Synced.

## Show Service B down

ArgoCD restores manual cluster edits, so scale Service B through Git.

1. In `apps/service-b/base/deployment.yaml`, set `replicas: 0`.
2. Commit and push `services-gitops`.
3. Wait for ArgoCD to sync.
4. Call `http://localhost:8080/api/combined` again.

Service A stays ready and returns HTTP `503`:

```json
{
  "error": "service-b-unavailable",
  "correlationId": "..."
}
```

Set `replicas` back to `1`, commit, and push to restore Service B.

## Release a new version

Change code in `service-a` or `service-b`, then from `services-gitops`:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\release.ps1 -Service service-a -Tag 1.0.1
```

The script builds `service-a:1.0.1`, loads it into minikube, and updates `apps/service-a/overlays/local/kustomization.yaml`. It refuses to reuse an existing tag.

Then commit and push `services-gitops`. ArgoCD deploys `1.0.1`. Do not rebuild `1.0.0`.

## Use the debug overlay

`overlays/local` is the default environment. `overlays/local-debug` is the example overlay: same app, `QUARKUS_LOG_LEVEL=DEBUG`.

To try it, change the Application path in `argocd/apps/service-a.yaml` or `argocd/apps/service-b.yaml` from `overlays/local` to `overlays/local-debug`, then commit and push.

## Stop the environment

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\down.ps1
```

This deletes the minikube cluster.

## Layout

```text
apps/service-a/base                 Service A Deployment, Service, ConfigMap
apps/service-a/overlays/local       default Service A environment and image tag
apps/service-a/overlays/local-debug debug log overlay
apps/service-b/...                  same shape for Service B
argocd/root.yaml                    app-of-apps root
argocd/apps/                        ArgoCD Applications for both services
scripts/up.ps1                      create cluster, load images, install ArgoCD
scripts/down.ps1                    delete the cluster
scripts/release.ps1                 build a new immutable tag and bump Git
docs/adr/                           decision notes
```

Inside the cluster, Service A calls `http://service-b:8080`. That URL comes from ConfigMap `service-a-config`, not from Java code.

## Decision notes

- [0001 minikube and local images](docs/adr/0001-minikube-and-local-images.md)
- [0002 Kustomize and repo layout](docs/adr/0002-kustomize-and-repo-layout.md)
- [0003 image tags and promotion](docs/adr/0003-image-tags-and-promotion.md)
- [0004 ArgoCD bootstrap](docs/adr/0004-argocd-bootstrap.md)
- [0005 Service A resilience](docs/adr/0005-resilience.md)
