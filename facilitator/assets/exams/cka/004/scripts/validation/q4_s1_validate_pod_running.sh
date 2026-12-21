#!/bin/bash
set -e

CTX="k3d-cluster"

# Q4 S1: Verify Pod tls-pod is Running and Ready in namespace tls-ns

kubectl --context "$CTX" get pod tls-pod -n tls-ns || {
  echo "Pod tls-pod not found in namespace tls-ns"
  exit 1
}

READY_STATUS=$(kubectl --context "$CTX" get pod tls-pod -n tls-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod tls-pod is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

echo "Q4 S1: Pod tls-pod running and ready validation successful"
exit 0
