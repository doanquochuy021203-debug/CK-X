#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q1 Setup: Tạo pod với command sai -> CrashLoopBackOff
kubectl create namespace troubleshoot-crash --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: crash-pod
  namespace: troubleshoot-crash
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    command: ["/bin/sh", "-c", "exit 1"]
EOF

echo "Setup completed for Question 1"
exit 0
