#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q8 S1: Kiểm tra file kubeconfig tồn tại
KUBECONFIG_FILE="/tmp/exam/dev-user.kubeconfig"

if [[ ! -f "$KUBECONFIG_FILE" ]]; then
    echo "Kubeconfig file not found at: $KUBECONFIG_FILE"
    exit 1
fi

echo "Kubeconfig file exists at $KUBECONFIG_FILE - validation successful"
exit 0
