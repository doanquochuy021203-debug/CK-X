#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q6 S2: Kiểm tra pod oom-pod có memory limit = 128Mi
kubectl get pod oom-pod -n troubleshoot-oom || {
    echo "Pod oom-pod not found in namespace troubleshoot-oom"
    exit 1
}

MEM_LIMIT=$(kubectl get pod oom-pod -n troubleshoot-oom -o jsonpath='{.spec.containers[0].resources.limits.memory}')
if [[ "$MEM_LIMIT" != "128Mi" ]]; then
    echo "Incorrect memory limit. Expected '128Mi', got '$MEM_LIMIT'"
    exit 1
fi

echo "Pod oom-pod has correct memory limit of 128Mi - validation successful"
exit 0
