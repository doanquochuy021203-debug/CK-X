#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q2 S1: Kiểm tra có ít nhất 1 pod của broken-deploy đang Running
RUNNING=$(kubectl get pods -n troubleshoot-image -l app=broken-app -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | awk '$0=="True"{n++} END{print n+0}')

if [[ "$RUNNING" -lt 1 ]]; then
    echo "No running pods found for broken-deploy. Running count: $RUNNING"
    exit 1
fi

echo "Deployment broken-deploy has $RUNNING running pod(s) - validation successful"
exit 0
