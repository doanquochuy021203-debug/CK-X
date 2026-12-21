#!/bin/bash
set -e

# Q9 setup: Tạo 2 deployment và service backend cho connectivity test

kubectl --context k3d-cluster create namespace connectivity-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo deployment frontend
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: frontend-app
  namespace: connectivity-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: frontend-app
  template:
    metadata:
      labels:
        app: frontend-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

# Tạo deployment backend
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend-app
  namespace: connectivity-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: backend-app
  template:
    metadata:
      labels:
        app: backend-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

# Tạo service backend dạng headless (sai) trên port 8080 → targetPort 80; clusterIP là immutable nên xóa service cũ trước
kubectl --context k3d-cluster delete service backend-svc -n connectivity-ns --ignore-not-found
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: backend-svc
  namespace: connectivity-ns
spec:
  clusterIP: None
  selector:
    app: backend-app
  ports:
  - port: 8080
    targetPort: 80
EOF

echo "Setup completed for Question 9"
exit 0
