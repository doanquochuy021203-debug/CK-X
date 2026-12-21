#!/bin/bash
set -e

# Q2 S2: Kiểm tra ClusterRole combined-reader đã có permissions được merge từ 2 base roles

kubectl --context k3d-cluster get clusterrole combined-reader || {
  echo "ClusterRole combined-reader not found"
  exit 1
}

# Kiểm tra có rules (merged từ base roles)
RULES=$(kubectl --context k3d-cluster get clusterrole combined-reader -o jsonpath='{.rules}')
if [[ -z "$RULES" ]] || [[ "$RULES" == "null" ]] || [[ "$RULES" == "[]" ]]; then
  echo "ClusterRole combined-reader has no rules — aggregation may not have happened yet or base ClusterRoles missing labels"
  exit 1
fi

# Kiểm tra có permission cho cả pods và secrets (từ 2 base ClusterRoles)
RESOURCES=$(kubectl --context k3d-cluster get clusterrole combined-reader -o jsonpath='{.rules[*].resources}')
if ! echo "$RESOURCES" | grep -q "pods"; then
  echo "ClusterRole combined-reader missing 'pods' resource from base-pod-reader aggregation"
  exit 1
fi
if ! echo "$RESOURCES" | grep -q "secrets"; then
  echo "ClusterRole combined-reader missing 'secrets' resource from base-secret-reader aggregation"
  exit 1
fi

echo "Q2 S2: ClusterRole combined-reader merged permissions validation successful"
exit 0
