#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
namespace prod
k -n prod delete hpa/web-app-hpa deployment/web-app --ignore-not-found --timeout=90s
k apply -f - <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-app, namespace: prod}
spec:
  replicas: 2
  selector: {matchLabels: {app: web-app}}
  template:
    metadata: {labels: {app: web-app}}
    spec:
      terminationGracePeriodSeconds: 2
      containers:
      - name: web
        image: nginx:1.27
        resources: {requests: {cpu: 100m, memory: 32Mi}}
YAML
k -n prod rollout status deployment/web-app --timeout=120s
