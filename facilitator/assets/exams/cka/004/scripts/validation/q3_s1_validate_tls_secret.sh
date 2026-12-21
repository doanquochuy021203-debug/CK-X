#!/bin/bash
set -e

# Q3 S1: Kiểm tra Secret exam-tls tồn tại với type kubernetes.io/tls trong namespace tls-ns

kubectl --context k3d-cluster get secret exam-tls -n tls-ns || {
  echo "Secret exam-tls not found in namespace tls-ns"
  exit 1
}

SECRET_TYPE=$(kubectl --context k3d-cluster get secret exam-tls -n tls-ns -o jsonpath='{.type}')
if [[ "$SECRET_TYPE" != "kubernetes.io/tls" ]]; then
  echo "Secret exam-tls has incorrect type. Expected 'kubernetes.io/tls', got '$SECRET_TYPE'"
  exit 1
fi

echo "Q3 S1: Secret exam-tls type validation successful"
exit 0
