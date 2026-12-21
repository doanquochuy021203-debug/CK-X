#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q3 Setup: Tạo deployment + service với selector sai
kubectl create namespace troubleshoot-svc --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-deploy
  namespace: troubleshoot-svc
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web-backend
  template:
    metadata:
      labels:
        app: web-backend
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: web-svc
  namespace: troubleshoot-svc
spec:
  selector:
    app: wrong-label
  ports:
  - port: 80
    targetPort: 80
EOF

echo "Setup completed for Question 3"
exit 0
