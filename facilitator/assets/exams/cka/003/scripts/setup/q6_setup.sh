#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q6 Setup: Tạo pod với memory limit quá nhỏ -> OOMKilled
kubectl create namespace troubleshoot-oom --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: oom-pod
  namespace: troubleshoot-oom
spec:
  containers:
  - name: oom-container
    image: nginx:1.25
    resources:
      requests:
        memory: "1Mi"
      limits:
        memory: "2Mi"
EOF

echo "Setup completed for Question 6"
exit 0
