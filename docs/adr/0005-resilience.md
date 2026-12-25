# ADR 0005: Service A resilience

## Status

Accepted

## Context

Service A calls Service B over HTTP. The assignment requires a defined behavior when B is slow or unavailable, and that behavior must be demonstrable by scaling B to 0.

## Decision

Service A uses a short timeout and a small retry budget, then returns HTTP `503` with:

```json
{
  "error": "service-b-unavailable",
  "correlationId": "..."
}
```

Service A readiness does **not** depend on Service B. If readiness failed whenever B was down, Kubernetes would take A out of rotation and the `503` demo would disappear.

Because ArgoCD self-heal restores Git state, scale B to 0 by committing `replicas: 0` in the Service B Deployment, not by leaving a manual `kubectl scale` in place.

## Consequences

- Scaling B to 0 is a Git change, then a restore to `replicas: 1`.
- Callers still reach Service A and observe the documented `503`.
- Correlation IDs continue to be generated and returned on the error path.
