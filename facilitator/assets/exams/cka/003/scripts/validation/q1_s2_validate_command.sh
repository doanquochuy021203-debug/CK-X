#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q1 S2: Kiểm tra pod crash-pod dùng đúng image và không có command override
kubectl get pod crash-pod -n troubleshoot-crash || {
    echo "Pod crash-pod not found in namespace troubleshoot-crash"
    exit 1
}

IMAGE=$(kubectl get pod crash-pod -n troubleshoot-crash -o jsonpath='{.spec.containers[0].image}')
if [[ "$IMAGE" != "nginx:1.25" ]]; then
    echo "Incorrect image. Expected 'nginx:1.25', got '$IMAGE'"
    exit 1
fi

# Kiểm tra command không phải exit 1 (không có command override hoặc command hợp lệ)
COMMAND=$(kubectl get pod crash-pod -n troubleshoot-crash -o jsonpath='{.spec.containers[0].command}' 2>/dev/null || echo "")
if [[ "$COMMAND" == *"exit 1"* ]]; then
    echo "Pod still has broken command: $COMMAND"
    exit 1
fi

echo "Pod crash-pod has correct image and no broken command - validation successful"
exit 0
