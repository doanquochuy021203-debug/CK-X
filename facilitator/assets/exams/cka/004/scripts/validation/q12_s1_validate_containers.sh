#!/bin/bash
set -e

# Q12 S1: Kiểm tra Pod sidecar-pod có 2 containers (app và log-collector)

kubectl --context k3d-cluster get pod sidecar-pod -n sidecar-ns || {
  echo "Pod sidecar-pod not found in namespace sidecar-ns"
  exit 1
}

CONTAINER_COUNT=$(kubectl --context k3d-cluster get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.containers}' | python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || kubectl --context k3d-cluster get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.containers[*].name}' | wc -w)

if [[ "$CONTAINER_COUNT" -lt 2 ]]; then
  echo "Pod sidecar-pod should have 2 containers. Found: $CONTAINER_COUNT"
  exit 1
fi

# Kiểm tra tên containers
CONTAINER_NAMES=$(kubectl --context k3d-cluster get pod sidecar-pod -n sidecar-ns -o jsonpath='{.spec.containers[*].name}')
if ! echo "$CONTAINER_NAMES" | grep -q "app"; then
  echo "Pod sidecar-pod missing container named 'app'. Got: $CONTAINER_NAMES"
  exit 1
fi
if ! echo "$CONTAINER_NAMES" | grep -q "log-collector"; then
  echo "Pod sidecar-pod missing container named 'log-collector'. Got: $CONTAINER_NAMES"
  exit 1
fi

echo "Q12 S1: Pod sidecar-pod containers validation successful"
exit 0
