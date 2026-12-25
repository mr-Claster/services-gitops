# ADR 0001: minikube and local image load

## Status

Accepted

## Context

The assignment needs a local Kubernetes cluster and locally stored images. kind and k3d are valid choices, but this machine already has minikube. The current minikube profile uses the Docker driver and the containerd runtime.

## Decision

Use minikube as the local cluster.

Build images with host Docker, then copy them into the cluster with `minikube image load`. Do not use a local registry for this reference setup.

Do not use `minikube docker-env`. That path expects the Docker runtime inside minikube. This cluster uses containerd, so host images are invisible until they are loaded.

## Consequences

- Bootstrap starts minikube with the Docker driver, 4 GB RAM, and 2 CPUs.
- Deployments use `imagePullPolicy: Never`, so Kubernetes never tries to pull `service-a:1.0.0` from Docker Hub.
- A new version must be loaded into minikube before ArgoCD can start the new Pod.
- `scripts/down.ps1` deletes the cluster. Host Docker images stay on the machine.
