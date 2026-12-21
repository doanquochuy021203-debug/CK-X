#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q2 S2: Kiểm tra deployment broken-deploy dùng image nginx:1.25
kubectl get deployment broken-deploy -n troubleshoot-image || {
    echo "Deployment broken-deploy not found in namespace troubleshoot-image"
    exit 1
}

IMAGE=$(kubectl get deployment broken-deploy -n troubleshoot-image -o jsonpath='{.spec.template.spec.containers[0].image}')
if [[ "$IMAGE" != "nginx:1.25" ]]; then
    echo "Incorrect image. Expected 'nginx:1.25', got '$IMAGE'"
    exit 1
fi

echo "Deployment broken-deploy uses correct image nginx:1.25 - validation successful"
exit 0
