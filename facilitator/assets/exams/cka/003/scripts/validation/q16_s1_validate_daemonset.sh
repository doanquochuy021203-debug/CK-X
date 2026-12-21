#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q16 S1: Kiểm tra DaemonSet monitoring-agent tồn tại trong default namespace
kubectl get daemonset monitoring-agent -n default || {
    echo "DaemonSet monitoring-agent not found in default namespace"
    exit 1
}

# Kiểm tra image
IMAGE=$(kubectl get daemonset monitoring-agent -n default -o jsonpath='{.spec.template.spec.containers[0].image}')
if [[ "$IMAGE" != "busybox:1.35" ]]; then
    echo "DaemonSet monitoring-agent has wrong image. Expected 'busybox:1.35', got '$IMAGE'"
    exit 1
fi

echo "DaemonSet monitoring-agent exists with correct image - validation successful"
exit 0
