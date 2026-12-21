#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q9 S2: Kiểm tra ClusterRoleBinding node-viewer-binding tồn tại với subject đúng
kubectl get clusterrolebinding node-viewer-binding || {
    echo "ClusterRoleBinding node-viewer-binding not found"
    exit 1
}

# Kiểm tra roleRef = node-viewer
ROLE_REF=$(kubectl get clusterrolebinding node-viewer-binding -o jsonpath='{.roleRef.name}')
if [[ "$ROLE_REF" != "node-viewer" ]]; then
    echo "ClusterRoleBinding references wrong role. Expected 'node-viewer', got '$ROLE_REF'"
    exit 1
fi

# Kiểm tra subject = user node-reader
SUBJECT=$(kubectl get clusterrolebinding node-viewer-binding -o jsonpath='{.subjects[0].name}')
if [[ "$SUBJECT" != "node-reader" ]]; then
    echo "ClusterRoleBinding has wrong subject. Expected 'node-reader', got '$SUBJECT'"
    exit 1
fi

echo "ClusterRoleBinding node-viewer-binding binds node-viewer to node-reader - validation successful"
exit 0
