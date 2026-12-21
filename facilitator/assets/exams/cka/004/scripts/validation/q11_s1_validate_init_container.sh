#!/bin/bash
set -e

# Q11 S1: Kiểm tra Pod init-pod có initContainer tên init-writer

kubectl --context k3d-cluster get pod init-pod -n init-ns || {
  echo "Pod init-pod not found in namespace init-ns"
  exit 1
}

# Kiểm tra initContainers tồn tại
INIT_CONTAINERS=$(kubectl --context k3d-cluster get pod init-pod -n init-ns -o jsonpath='{.spec.initContainers}')
if [[ -z "$INIT_CONTAINERS" ]] || [[ "$INIT_CONTAINERS" == "null" ]]; then
  echo "Pod init-pod has no initContainers"
  exit 1
fi

INIT_NAME=$(kubectl --context k3d-cluster get pod init-pod -n init-ns -o jsonpath='{.spec.initContainers[0].name}')
if [[ "$INIT_NAME" != "init-writer" ]]; then
  echo "InitContainer name incorrect. Expected 'init-writer', got '$INIT_NAME'"
  exit 1
fi

echo "Q11 S1: Pod init-pod initContainer validation successful"
exit 0
