#!/bin/bash
set -e

# Q5 S2: Kiểm tra Role configmap-reader và RoleBinding app-reader-binding tồn tại đúng

kubectl --context k3d-cluster get role configmap-reader -n sa-rbac-ns || {
  echo "Role configmap-reader not found in namespace sa-rbac-ns"
  exit 1
}

# Kiểm tra resources bao gồm configmaps
RESOURCES=$(kubectl --context k3d-cluster get role configmap-reader -n sa-rbac-ns -o jsonpath='{.rules[*].resources}')
if ! echo "$RESOURCES" | grep -q "configmaps"; then
  echo "Role configmap-reader missing 'configmaps' resource. Got: $RESOURCES"
  exit 1
fi

kubectl --context k3d-cluster get rolebinding app-reader-binding -n sa-rbac-ns || {
  echo "RoleBinding app-reader-binding not found in namespace sa-rbac-ns"
  exit 1
}

# Kiểm tra RoleBinding bind đến SA đúng
SUBJECT=$(kubectl --context k3d-cluster get rolebinding app-reader-binding -n sa-rbac-ns -o jsonpath='{.subjects[*].name}')
if ! echo "$SUBJECT" | grep -q "app-reader-sa"; then
  echo "RoleBinding app-reader-binding does not bind to ServiceAccount 'app-reader-sa'. Got: $SUBJECT"
  exit 1
fi

SA="system:serviceaccount:sa-rbac-ns:app-reader-sa"
if [[ "$(kubectl --context k3d-cluster auth can-i list configmaps --as="$SA" -n sa-rbac-ns)" != "yes" ]] ||  [[ "$(kubectl --context k3d-cluster auth can-i delete configmaps --as="$SA" -n sa-rbac-ns)" != "no" ]]; then
  echo "app-reader-sa must be allowed to list and denied delete configmaps"
  exit 1
fi

echo "Q5 S2: Role, binding, and effective permissions validated"
exit 0
