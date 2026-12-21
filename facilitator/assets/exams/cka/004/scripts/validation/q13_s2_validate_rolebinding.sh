#!/bin/bash
set -e

# Q13 S2: Kiểm tra RoleBinding configmap-list-binding bind đúng SA limited-sa

kubectl --context k3d-cluster get rolebinding configmap-list-binding -n rbac-fix-ns || {
  echo "RoleBinding configmap-list-binding not found in namespace rbac-fix-ns"
  exit 1
}

# Kiểm tra roleRef
ROLE_REF=$(kubectl --context k3d-cluster get rolebinding configmap-list-binding -n rbac-fix-ns -o jsonpath='{.roleRef.name}')
if [[ "$ROLE_REF" != "configmap-list-role" ]]; then
  echo "RoleBinding roleRef incorrect. Expected 'configmap-list-role', got '$ROLE_REF'"
  exit 1
fi

# Kiểm tra subject SA limited-sa
SUBJECT_NAME=$(kubectl --context k3d-cluster get rolebinding configmap-list-binding -n rbac-fix-ns -o jsonpath='{.subjects[*].name}')
if ! echo "$SUBJECT_NAME" | grep -q "limited-sa"; then
  echo "RoleBinding does not bind to ServiceAccount 'limited-sa'. Got: $SUBJECT_NAME"
  exit 1
fi

# Kiểm tra auth can-i
CAN_I=$(kubectl --context k3d-cluster auth can-i list configmaps --as=system:serviceaccount:rbac-fix-ns:limited-sa -n rbac-fix-ns 2>/dev/null || echo "no")
if [[ "$CAN_I" != "yes" ]]; then
  echo "ServiceAccount limited-sa still cannot list configmaps in rbac-fix-ns. Got: $CAN_I"
  exit 1
fi

CAN_DELETE=$(kubectl --context k3d-cluster auth can-i delete configmaps --as=system:serviceaccount:rbac-fix-ns:limited-sa -n rbac-fix-ns 2>/dev/null || echo "no")
if [[ "$CAN_DELETE" != "no" ]]; then
  echo "ServiceAccount limited-sa must not be allowed to delete configmaps. Got: $CAN_DELETE"
  exit 1
fi

echo "Q13 S2: RoleBinding and allowed/denied effective permissions validated"
exit 0
