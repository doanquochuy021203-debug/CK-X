#!/bin/bash
set -e

CTX="k3d-cluster"

# Q14 S1: Verify Pod memory-hog is Running and Ready in namespace oom-fix-ns

kubectl --context "$CTX" get pod memory-hog -n oom-fix-ns || {
  echo "Pod memory-hog not found in namespace oom-fix-ns"
  exit 1
}

READY_STATUS=$(kubectl --context "$CTX" get pod memory-hog -n oom-fix-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod memory-hog is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

echo "Q14 S1: Pod memory-hog running and ready validation successful"
exit 0
