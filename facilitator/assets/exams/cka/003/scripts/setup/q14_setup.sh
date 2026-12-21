#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q14 Setup: Tạo deployment lb-deploy trước
kubectl create namespace lb-ns --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: lb-deploy
  namespace: lb-ns
spec:
  replicas: 2
  selector:
    matchLabels:
      app: lb-app
  template:
    metadata:
      labels:
        app: lb-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

echo "Setup completed for Question 14"
exit 0
