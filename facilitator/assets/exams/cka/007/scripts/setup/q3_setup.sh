#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=hpa-lab
k() { kubectl --context "$ctx" "$@"; }
k create namespace "$ns" --dry-run=client -o yaml | k apply -f - >/dev/null || exit 1
# Re-run: remove the candidate's changes (requests, memory metric, behavior) by recreating both objects.
k -n "$ns" delete hpa search --ignore-not-found=true --wait=true >/dev/null 2>&1 || true
k -n "$ns" delete deployment search --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1 || true
# Deployment without any resources: the HPA cannot compute CPU utilization (FailedGetResourceMetric, ScalingActive=False).
cat <<'YAML' | k apply -f - >/dev/null || exit 1
apiVersion: apps/v1
kind: Deployment
metadata:
  name: search
  namespace: hpa-lab
  labels: {app: search}
spec:
  replicas: 2
  selector:
    matchLabels: {app: search}
  template:
    metadata:
      labels: {app: search}
    spec:
      terminationGracePeriodSeconds: 5
      containers:
      - name: search
        image: nginx:1.27
        imagePullPolicy: IfNotPresent
        ports:
        - containerPort: 80
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: search
  namespace: hpa-lab
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: search
  minReplicas: 2
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 50
YAML
k -n "$ns" rollout status deployment/search --timeout=120s >/dev/null 2>&1 || echo "warning: deployment search not rolled out" >&2
exit 0
