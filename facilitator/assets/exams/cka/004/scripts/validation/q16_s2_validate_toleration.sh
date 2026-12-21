#!/bin/bash
set -e

# Q16 S2: Kiểm tra Pod tainted-pod có toleration đúng cho taint env=production:NoSchedule

kubectl --context k3d-cluster get pod tainted-pod -n taint-ns || {
  echo "Pod tainted-pod not found in namespace taint-ns"
  exit 1
}

# Kiểm tra tolerations tồn tại
TOLERATIONS=$(kubectl --context k3d-cluster get pod tainted-pod -n taint-ns -o jsonpath='{.spec.tolerations}')
if [[ -z "$TOLERATIONS" ]] || [[ "$TOLERATIONS" == "null" ]]; then
  echo "Pod tainted-pod has no tolerations"
  exit 1
fi

# Kiểm tra đúng key, value, operator và effect.
TOLERATION=$(kubectl --context k3d-cluster get pod tainted-pod -n taint-ns -o jsonpath='{range .spec.tolerations[*]}{.key}:{.operator}:{.value}:{.effect}{"\n"}{end}')
if ! echo "$TOLERATION" | grep -Fxq "env:Equal:production:NoSchedule"; then
  echo "Pod tainted-pod missing exact env=production:NoSchedule toleration. Got: $TOLERATION"
  exit 1
fi
TARGET_SELECTOR=$(kubectl --context k3d-cluster get pod tainted-pod -n taint-ns -o jsonpath='{.spec.nodeSelector.cka004-taint-target}')
if [[ "$TARGET_SELECTOR" != "true" ]]; then
  echo "Pod is not pinned to the dynamically selected Q16 worker"
  exit 1
fi

NODE_NAME=$(kubectl --context k3d-cluster get pod tainted-pod -n taint-ns -o jsonpath='{.spec.nodeName}')
[[ -n "$NODE_NAME" ]] || { echo "Pod has not been scheduled"; exit 1; }
if [[ "$(kubectl --context k3d-cluster get node "$NODE_NAME" -o jsonpath='{.metadata.labels.cka004-taint-target}')" != "true" ]]; then
  echo "Pod was not scheduled on the Q16 target worker: $NODE_NAME"
  exit 1
fi

echo "Q16 S2: Pod tainted-pod toleration validation successful"
exit 0
