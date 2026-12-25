# ADR 0003: Immutable image tags and promotion

## Status

Accepted

## Context

The assignment forbids mutable tags. A new version must be deployed by a Git change that ArgoCD picks up, never by rebuilding or re-pushing the same tag.

## Decision

Use explicit tags such as `1.0.0` and `1.0.1`. Never deploy `latest`.

The live tag lives in each service overlay:

```yaml
images:
  - name: service-a
    newTag: "1.0.0"
```

`scripts/release.ps1` builds a new tag, loads it into minikube, and updates that overlay. It refuses to continue if the tag already exists.

`minikube image load` is called with `--overwrite=false` so an existing cluster tag cannot be silently replaced.

## Consequences

- Promotion is: build new tag, load it, commit the overlay tag, push `services-gitops`.
- Rolling back is the same process with an older tag that is still present in minikube, or by loading that older tag again only if it was never overwritten.
- Rebuilding `1.0.0` in place is rejected.
