#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q17 Setup: Tạo deployment web-deploy trong pdb-ns
kubectl create namespace pdb-ns --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-deploy
  namespace: pdb-ns
spec:
  replicas: 3
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
EOF

echo "Setup completed for Question 17"
exit 0
