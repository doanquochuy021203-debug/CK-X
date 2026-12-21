#!/bin/bash
set -e

# Q13 S1: Kiểm tra Role configmap-list-role tồn tại trong rbac-fix-ns với đúng permissions

kubectl --context k3d-cluster get role configmap-list-role -n rbac-fix-ns || {
  echo "Role configmap-list-role not found in namespace rbac-fix-ns"
  exit 1
}

# Kiểm tra resource configmaps
RESOURCES=$(kubectl --context k3d-cluster get role configmap-list-role -n rbac-fix-ns -o jsonpath='{.rules[*].resources}')
if ! echo "$RESOURCES" | grep -q "configmaps"; then
  echo "Role configmap-list-role missing 'configmaps' resource. Got: $RESOURCES"
  exit 1
fi

# Kiểm tra verbs: get, list, watch
VERBS=$(kubectl --context k3d-cluster get role configmap-list-role -n rbac-fix-ns -o jsonpath='{.rules[*].verbs}')
for VERB in get list watch; do
  if ! echo "$VERBS" | grep -q "$VERB"; then
    echo "Role configmap-list-role missing verb '$VERB'. Got: $VERBS"
    exit 1
  fi
done

echo "Q13 S1: Role configmap-list-role validation successful"
exit 0
