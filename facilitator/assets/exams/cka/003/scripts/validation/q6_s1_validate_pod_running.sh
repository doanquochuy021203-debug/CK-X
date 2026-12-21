#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q6 S1: Kiểm tra pod oom-pod đang Running
POD_STATUS=$(kubectl get pod oom-pod -n troubleshoot-oom -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "NOT_FOUND")

if [[ "$POD_STATUS" != "True" ]]; then
    echo "Pod oom-pod is not Ready. Ready condition: $POD_STATUS"
    exit 1
fi

echo "Pod oom-pod is Ready - validation successful"
exit 0
