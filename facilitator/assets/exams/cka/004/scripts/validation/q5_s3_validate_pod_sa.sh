#!/bin/bash
set -e

CTX="k3d-cluster"

# Q5 S3: Verify Pod sa-test-pod is Running and Ready with serviceAccountName app-reader-sa

kubectl --context "$CTX" get pod sa-test-pod -n sa-rbac-ns || {
  echo "Pod sa-test-pod not found in namespace sa-rbac-ns"
  exit 1
}

READY_STATUS=$(kubectl --context "$CTX" get pod sa-test-pod -n sa-rbac-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod sa-test-pod is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

SA_NAME=$(kubectl --context "$CTX" get pod sa-test-pod -n sa-rbac-ns -o jsonpath='{.spec.serviceAccountName}')
if [[ "$SA_NAME" != "app-reader-sa" ]]; then
  echo "Pod sa-test-pod has incorrect serviceAccountName. Expected 'app-reader-sa', got '$SA_NAME'"
  exit 1
fi

echo "Q5 S3: Pod sa-test-pod serviceAccount validation successful"
exit 0
