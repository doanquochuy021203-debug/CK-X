#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q3 S1: Kiểm tra service web-svc có endpoints không rỗng
kubectl get service web-svc -n troubleshoot-svc || {
    echo "Service web-svc not found in namespace troubleshoot-svc"
    exit 1
}

ENDPOINTS=$(kubectl get endpoints web-svc -n troubleshoot-svc -o jsonpath='{.subsets[0].addresses}' 2>/dev/null || echo "")
if [[ -z "$ENDPOINTS" ]] || [[ "$ENDPOINTS" == "null" ]]; then
    echo "Service web-svc has no endpoints. Selector may still be wrong."
    exit 1
fi

echo "Service web-svc has endpoints - validation successful"
exit 0
