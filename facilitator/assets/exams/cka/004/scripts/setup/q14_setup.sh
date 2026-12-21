#!/bin/bash
set -e

# Q14 setup: Tạo namespace và pod memory-hog với limit quá nhỏ (sẽ OOMKilled)

kubectl --context k3d-cluster create namespace oom-fix-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: memory-hog
  namespace: oom-fix-ns
spec:
  containers:
  - name: nginx
    image: nginx:1.25
    resources:
      requests:
        memory: "2Mi"
      limits:
        memory: "2Mi"
EOF

echo "Setup completed for Question 14"
exit 0
