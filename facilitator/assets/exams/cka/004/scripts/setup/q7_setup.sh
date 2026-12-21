#!/bin/bash
set -e

# Q7 setup: Tạo namespace netpol-isolation-ns và deployment để thí sinh tạo NetworkPolicy

kubectl --context k3d-cluster create namespace netpol-isolation-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Label namespace để namespaceSelector hoạt động
kubectl --context k3d-cluster label namespace netpol-isolation-ns kubernetes.io/metadata.name=netpol-isolation-ns --overwrite

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: isolated-app
  namespace: netpol-isolation-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: isolated-app
  template:
    metadata:
      labels:
        app: isolated-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

kubectl --context k3d-cluster create namespace netpol-outsider-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: netpol-outsider
  namespace: netpol-outsider-ns
spec:
  containers:
  - name: tester
    image: busybox:1.35
    command: ["/bin/sh", "-c", "sleep 3600"]
EOF
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: isolated-app-svc
  namespace: netpol-isolation-ns
spec:
  selector:
    app: isolated-app
  ports:
  - port: 80
    targetPort: 80
EOF

echo "Setup completed for Question 7"
exit 0
