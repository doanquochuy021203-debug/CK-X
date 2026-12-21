#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q10 S2: Verify ClusterRoleBinding binds sa-node-viewer to cluster-reader-sa and auth can-i passes
kubectl get clusterrolebinding cluster-reader-sa-binding >/dev/null || {
  echo "ClusterRoleBinding cluster-reader-sa-binding not found" >&2
  exit 1
}

ROLE_REF=$(kubectl get clusterrolebinding cluster-reader-sa-binding -o jsonpath='{.roleRef.name}')
[[ "$ROLE_REF" == "sa-node-viewer" ]] || {
  echo "Expected roleRef.name 'sa-node-viewer', got '$ROLE_REF'" >&2
  exit 1
}

KIND=$(kubectl get clusterrolebinding cluster-reader-sa-binding -o jsonpath='{.subjects[0].kind}')
NAME=$(kubectl get clusterrolebinding cluster-reader-sa-binding -o jsonpath='{.subjects[0].name}')
NS=$(kubectl get clusterrolebinding cluster-reader-sa-binding -o jsonpath='{.subjects[0].namespace}')
[[ "$KIND/$NAME/$NS" == "ServiceAccount/cluster-reader-sa/rbac-sa" ]] || {
  echo "Unexpected subject '$KIND/$NAME/$NS', expected 'ServiceAccount/cluster-reader-sa/rbac-sa'" >&2
  exit 1
}

CAN_I=$(kubectl auth can-i list nodes --as=system:serviceaccount:rbac-sa:cluster-reader-sa 2>/dev/null || echo "no")
[[ "$CAN_I" == "yes" ]] || {
  echo "ServiceAccount cannot list nodes (auth can-i returned: $CAN_I)" >&2
  exit 1
}

echo "ClusterRoleBinding and RBAC permission verified - validation successful"
exit 0
