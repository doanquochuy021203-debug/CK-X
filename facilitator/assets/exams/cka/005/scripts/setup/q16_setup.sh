#!/usr/bin/env bash
set -u
kubectl --context cka-c1 create namespace rollout-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f - || exit 1
kubectl --context cka-c1 -n rollout-lab delete deployment/api hpa/api --ignore-not-found=true
kubectl --context cka-c1 -n rollout-lab apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
  namespace: rollout-lab
spec:
  replicas: 4
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
        - name: nginx
          image: nginx:1.25
          ports:
            - containerPort: 80
          resources:
            requests:
              cpu: 100m
              memory: 64Mi
            limits:
              cpu: 500m
              memory: 256Mi
EOF
exit $?
