# ADR 0004: ArgoCD bootstrap

## Status

Accepted

## Context

ArgoCD must install into the local cluster and reconcile from GitHub. Application definitions themselves must live in Git. After bootstrap, the normal deploy path must not use `kubectl apply` for the services.

## Decision

Install a pinned ArgoCD version (`v3.6.7`) from the official manifests.

Use the app-of-apps pattern:

- `argocd/root.yaml` is applied once by `scripts/up.ps1`
- the root Application syncs `argocd/apps`
- `argocd/apps/service-b.yaml` deploys `apps/service-b/overlays/local`
- `argocd/apps/service-a.yaml` deploys `apps/service-a/overlays/local`

Child Applications live in `argocd/apps` so the root Application does not manage `root.yaml` itself.

The current GitHub repos are public, so ArgoCD needs no credentials by default. If a repo is later made private, set `GITHUB_TOKEN` before running `scripts/up.ps1`. The token is written into a cluster Secret and is never committed.

## Consequences

- `services-gitops` must be pushed to GitHub `main` before ArgoCD can sync.
- Bootstrap is the only step that applies Kubernetes YAML by hand.
- Later changes go through Git. Auto-sync and self-heal put the cluster back to the Git state.
