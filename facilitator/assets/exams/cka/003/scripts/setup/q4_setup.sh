#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q4 Setup: Tạo namespace với ResourceQuota nhỏ + deployment pending
kubectl create namespace troubleshoot-quota --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: v1
kind: ResourceQuota
metadata:
  name: tight-quota
  namespace: troubleshoot-quota
spec:
  hard:
    pods: "1"
    requests.cpu: "100m"
    requests.memory: "100Mi"
    limits.cpu: "200m"
    limits.memory: "200Mi"
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: quota-deploy
  namespace: troubleshoot-quota
spec:
  replicas: 2
  selector:
    matchLabels:
      app: quota-app
  template:
    metadata:
      labels:
        app: quota-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        resources:
          requests:
            cpu: "200m"
            memory: "200Mi"
          limits:
            cpu: "500m"
            memory: "500Mi"
EOF

echo "Setup completed for Question 4"
exit 0
