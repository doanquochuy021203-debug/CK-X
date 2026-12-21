#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q4 S1: Kiểm tra deployment quota-deploy có ít nhất 1 pod Running
RUNNING=$(kubectl get pods -n troubleshoot-quota -l app=quota-app -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | awk '$0=="True"{n++} END{print n+0}')

if [[ "$RUNNING" -lt 1 ]]; then
    echo "No running pods for quota-deploy. ResourceQuota may still be too restrictive. Running count: $RUNNING"
    exit 1
fi

echo "quota-deploy has $RUNNING running pod(s) - validation successful"
exit 0
