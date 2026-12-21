#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q2 Setup: Tạo deployment với image tag sai -> ImagePullBackOff
kubectl create namespace troubleshoot-image --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: broken-deploy
  namespace: troubleshoot-image
spec:
  replicas: 2
  selector:
    matchLabels:
      app: broken-app
  template:
    metadata:
      labels:
        app: broken-app
    spec:
      containers:
      - name: nginx
        image: nginx:99.99
EOF

echo "Setup completed for Question 2"
exit 0
