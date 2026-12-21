#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

D=$(kubectl get ds monitoring-agent -n default -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null || true)
R=$(kubectl get ds monitoring-agent -n default -o jsonpath='{.status.numberReady}' 2>/dev/null || true)
N=$(kubectl get nodes --no-headers | wc -l)

if [[ -z "$D" || -z "$R" || "$N" -le 0 ]]; then
  echo "Invalid DaemonSet or node counts (desired='$D', ready='$R', nodes='$N')" >&2
  exit 1
fi

if [[ "$D" -ne "$N" || "$R" -ne "$N" ]]; then
  echo "DaemonSet pod count mismatch (desired=$D, ready=$R, nodes=$N)" >&2
  exit 1
fi

echo "DaemonSet monitoring-agent runs on all $N nodes - validation successful"
exit 0
