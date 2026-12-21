#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q9 Setup: Không cần setup đặc biệt (RBAC cluster-scoped)
# Đảm bảo không có ClusterRole/ClusterRoleBinding cũ
kubectl delete clusterrole node-viewer --ignore-not-found=true
kubectl delete clusterrolebinding node-viewer-binding --ignore-not-found=true

echo "Setup completed for Question 9"
exit 0
