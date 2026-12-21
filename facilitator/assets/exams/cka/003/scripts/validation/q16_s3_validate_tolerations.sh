#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

T=$(kubectl get ds monitoring-agent -n default -o jsonpath='{.spec.template.spec.tolerations}' 2>/dev/null || true)
if [[ "$T" != *"ckx-q16"* || "$T" != *"monitoring"* || "$T" != *"NoSchedule"* ]]; then
  echo "DaemonSet monitoring-agent missing toleration for ckx-q16=monitoring:NoSchedule (got: $T)" >&2
  exit 1
fi

echo "DaemonSet monitoring-agent has required toleration - validation successful"
exit 0
