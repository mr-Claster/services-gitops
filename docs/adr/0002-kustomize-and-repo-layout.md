# ADR 0002: Kustomize and three-repo layout

## Status

Accepted

## Context

The assignment asks for a justified split between application code and deployment config, plus at least one environment overlay.

## Decision

Keep three GitHub repositories:

- `service-a`: Java caller, tests, Dockerfile
- `service-b`: Java callee, tests, Dockerfile
- `services-gitops`: Kubernetes manifests, ArgoCD Applications, bootstrap scripts, README, ADRs

Package the cluster objects with Kustomize:

- `apps/<service>/base` holds the Deployment, Service, probes, and Service A ConfigMap
- `apps/<service>/overlays/local` is the environment ArgoCD deploys
- `apps/<service>/overlays/local-debug` is the example overlay and only changes log level to `DEBUG`

Helm is not used. kubectl already includes Kustomize, and two services do not need a chart.

## Consequences

- A version bump is a change in `services-gitops`, not a Java commit.
- Service repos no longer carry `kubernetes.yaml`.
- ArgoCD reads only `services-gitops`. The Java repos are used to build images.
