#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q1 S1: Kiểm tra pod crash-pod đang Running
POD_STATUS=$(kubectl get pod crash-pod -n troubleshoot-crash -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "NOT_FOUND")

if [[ "$POD_STATUS" != "True" ]]; then
    echo "Pod crash-pod is not Ready. Ready condition: $POD_STATUS"
    exit 1
fi

echo "Pod crash-pod is Ready - validation successful"
exit 0
