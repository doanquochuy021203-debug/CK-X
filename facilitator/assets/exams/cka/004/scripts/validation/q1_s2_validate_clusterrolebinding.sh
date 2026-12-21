#!/bin/bash
set -e

# Q1 S2: Kiểm tra ClusterRoleBinding resource-viewer-binding tồn tại và bind đúng user

kubectl --context k3d-cluster get clusterrolebinding resource-viewer-binding || {
  echo "ClusterRoleBinding resource-viewer-binding not found"
  exit 1
}

# Kiểm tra roleRef
ROLE_REF=$(kubectl --context k3d-cluster get clusterrolebinding resource-viewer-binding -o jsonpath='{.roleRef.name}')
if [[ "$ROLE_REF" != "resource-viewer" ]]; then
  echo "ClusterRoleBinding roleRef incorrect. Expected 'resource-viewer', got '$ROLE_REF'"
  exit 1
fi

# Kiểm tra subject user cluster-viewer
SUBJECT=$(kubectl --context k3d-cluster get clusterrolebinding resource-viewer-binding -o jsonpath='{.subjects[*].name}')
if ! echo "$SUBJECT" | grep -q "cluster-viewer"; then
  echo "ClusterRoleBinding does not bind to user 'cluster-viewer'. Got: $SUBJECT"
  exit 1
fi

echo "Q1 S2: ClusterRoleBinding resource-viewer-binding validation successful"
exit 0
