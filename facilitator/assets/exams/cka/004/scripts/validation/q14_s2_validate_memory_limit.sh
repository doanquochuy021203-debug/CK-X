#!/bin/bash
set -e

# Q14 S2: Kiểm tra Pod memory-hog có memory limit = 256Mi

kubectl --context k3d-cluster get pod memory-hog -n oom-fix-ns || {
  echo "Pod memory-hog not found in namespace oom-fix-ns"
  exit 1
}

MEMORY_LIMIT=$(kubectl --context k3d-cluster get pod memory-hog -n oom-fix-ns -o jsonpath='{.spec.containers[0].resources.limits.memory}')
if [[ -z "$MEMORY_LIMIT" ]]; then
  echo "Pod memory-hog has no memory limit set"
  exit 1
fi

# Chấp nhận 256Mi hoặc 268435456 (bytes)
if [[ "$MEMORY_LIMIT" != "256Mi" ]] && [[ "$MEMORY_LIMIT" != "268435456" ]]; then
  echo "Pod memory-hog memory limit incorrect. Expected '256Mi', got '$MEMORY_LIMIT'"
  exit 1
fi

echo "Q14 S2: Pod memory-hog memory limit validation successful"
exit 0
