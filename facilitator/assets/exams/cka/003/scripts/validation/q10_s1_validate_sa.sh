#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q10 S1: Kiểm tra ServiceAccount cluster-reader-sa tồn tại trong rbac-sa
kubectl get serviceaccount cluster-reader-sa -n rbac-sa || {
    echo "ServiceAccount cluster-reader-sa not found in namespace rbac-sa"
    exit 1
}

echo "ServiceAccount cluster-reader-sa exists in namespace rbac-sa - validation successful"
exit 0
