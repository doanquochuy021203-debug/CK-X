#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q9 S1: Kiểm tra ClusterRole node-viewer tồn tại với verbs đúng
kubectl get clusterrole node-viewer || {
    echo "ClusterRole node-viewer not found"
    exit 1
}

# Kiểm tra resources = nodes
RESOURCES=$(kubectl get clusterrole node-viewer -o jsonpath='{.rules[0].resources}')
if [[ "$RESOURCES" != *"nodes"* ]]; then
    echo "ClusterRole node-viewer does not have 'nodes' in resources. Got: $RESOURCES"
    exit 1
fi

# Kiểm tra verbs bao gồm list
VERBS=$(kubectl get clusterrole node-viewer -o jsonpath='{.rules[0].verbs}')
if [[ "$VERBS" != *"list"* ]]; then
    echo "ClusterRole node-viewer missing 'list' verb. Got: $VERBS"
    exit 1
fi

echo "ClusterRole node-viewer exists with correct resources and verbs - validation successful"
exit 0
