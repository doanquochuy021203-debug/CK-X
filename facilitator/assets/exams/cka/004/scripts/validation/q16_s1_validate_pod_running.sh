#!/bin/bash
set -e

CTX="k3d-cluster"

# Q16 S1: Verify Pod tainted-pod is Running and Ready in namespace taint-ns

kubectl --context "$CTX" get pod tainted-pod -n taint-ns || {
  echo "Pod tainted-pod not found in namespace taint-ns"
  exit 1
}

READY_STATUS=$(kubectl --context "$CTX" get pod tainted-pod -n taint-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod tainted-pod is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

echo "Q16 S1: Pod tainted-pod running and ready validation successful"
exit 0
