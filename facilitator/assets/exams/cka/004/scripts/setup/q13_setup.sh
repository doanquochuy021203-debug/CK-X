#!/bin/bash
set -e

# Q13 setup: Tạo namespace, ServiceAccount thiếu quyền, và pod dùng SA đó

kubectl --context k3d-cluster create namespace rbac-fix-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo ServiceAccount thiếu quyền
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: ServiceAccount
metadata:
  name: limited-sa
  namespace: rbac-fix-ns
EOF

# Tạo pod dùng SA limited-sa (pod này chạy được nhưng SA không có quyền list configmaps)
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Pod
metadata:
  name: rbac-test-pod
  namespace: rbac-fix-ns
spec:
  serviceAccountName: limited-sa
  containers:
  - name: kubectl
    image: registry.k8s.io/kubectl:v1.31.14
    args: ["proxy", "--port=8001"]
EOF

echo "Setup completed for Question 13"
exit 0
