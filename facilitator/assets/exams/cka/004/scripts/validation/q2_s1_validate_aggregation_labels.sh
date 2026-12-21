#!/bin/bash
set -e

# Q2 S1: Kiểm tra ClusterRole combined-reader có aggregationRule với đúng label selector

kubectl --context k3d-cluster get clusterrole combined-reader || {
  echo "ClusterRole combined-reader not found"
  exit 1
}

# Kiểm tra aggregationRule tồn tại
AGGREGATION_RULE=$(kubectl --context k3d-cluster get clusterrole combined-reader -o jsonpath='{.aggregationRule}')
if [[ -z "$AGGREGATION_RULE" ]]; then
  echo "ClusterRole combined-reader does not have aggregationRule"
  exit 1
fi

# Kiểm tra label selector đúng
LABEL_SELECTOR=$(kubectl --context k3d-cluster get clusterrole combined-reader -o jsonpath='{.aggregationRule.clusterRoleSelectors[*].matchLabels}')
if ! echo "$LABEL_SELECTOR" | grep -q "aggregate-to-combined"; then
  echo "aggregationRule missing expected label 'rbac.example.com/aggregate-to-combined'. Got: $LABEL_SELECTOR"
  exit 1
fi

echo "Q2 S1: ClusterRole combined-reader aggregationRule validation successful"
exit 0
