#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q18 S2: Kiểm tra deployment stuck-deploy đang dùng image nginx:1.25 (sau rollback)
kubectl get deployment stuck-deploy -n rollout-ns || {
    echo "Deployment stuck-deploy not found in namespace rollout-ns"
    exit 1
}

IMAGE=$(kubectl get deployment stuck-deploy -n rollout-ns -o jsonpath='{.spec.template.spec.containers[0].image}')
if [[ "$IMAGE" != "nginx:1.25" ]]; then
    echo "Deployment stuck-deploy still has wrong image after rollback. Expected 'nginx:1.25', got '$IMAGE'"
    exit 1
fi

echo "Deployment stuck-deploy rolled back to correct image nginx:1.25 - validation successful"
exit 0
