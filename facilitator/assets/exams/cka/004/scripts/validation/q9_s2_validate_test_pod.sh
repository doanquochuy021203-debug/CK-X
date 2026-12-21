#!/bin/bash
set -e

# Q9 S2: Kiểm tra Pod connectivity-test đang Running trong namespace connectivity-ns

kubectl --context k3d-cluster get pod connectivity-test -n connectivity-ns || {
  echo "Pod connectivity-test not found in namespace connectivity-ns"
  exit 1
}

READY_STATUS=$(kubectl --context k3d-cluster get pod connectivity-test -n connectivity-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod connectivity-test is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

# Verify service connectivity from the submitted test pod with a bounded wait.
kubectl --context k3d-cluster exec -n connectivity-ns connectivity-test -- wget -T 5 -qO- http://backend-svc:8080/ >/dev/null

echo "Q9 S2: Pod connectivity-test running validation successful"
exit 0
