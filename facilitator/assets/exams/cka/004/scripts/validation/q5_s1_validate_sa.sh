#!/bin/bash
set -e

# Q5 S1: Kiểm tra ServiceAccount app-reader-sa tồn tại trong namespace sa-rbac-ns

kubectl --context k3d-cluster get serviceaccount app-reader-sa -n sa-rbac-ns || {
  echo "ServiceAccount app-reader-sa not found in namespace sa-rbac-ns"
  exit 1
}

echo "Q5 S1: ServiceAccount app-reader-sa validation successful"
exit 0
