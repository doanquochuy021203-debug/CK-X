#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e
kubectl create namespace rollout-ns --dry-run=client -o yaml | kubectl apply -f -
kubectl delete deploy stuck-deploy -n rollout-ns --ignore-not-found=true
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: stuck-deploy
  namespace: rollout-ns
spec:
  replicas: 2
  selector:
    matchLabels:
      app: stuck-app
  template:
    metadata:
      labels:
        app: stuck-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
EOF
ready=0
for ((attempt=0; attempt<90; attempt++)); do
  if [[ $(kubectl get deploy stuck-deploy -n rollout-ns -o jsonpath='{.status.readyReplicas}' 2>/dev/null) == 2 ]]; then ready=1; break; fi
  sleep 2
done
[[ "$ready" == 1 ]] || { echo "Deployment readiness timed out after 180s" >&2; exit 1; }
kubectl set image deploy/stuck-deploy nginx=nginx:broken-version-999 -n rollout-ns
