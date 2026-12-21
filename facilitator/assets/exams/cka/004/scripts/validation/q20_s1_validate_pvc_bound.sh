#!/bin/bash
set -e

# Q20 S1: Kiểm tra PVC shared-pvc đang Bound trong namespace rwx-ns

kubectl --context k3d-cluster get pvc shared-pvc -n rwx-ns || {
  echo "PVC shared-pvc not found in namespace rwx-ns"
  exit 1
}

PVC_STATUS=$(kubectl --context k3d-cluster get pvc shared-pvc -n rwx-ns -o jsonpath='{.status.phase}')
if [[ "$PVC_STATUS" != "Bound" ]]; then
  echo "PVC shared-pvc is not Bound. Current status: $PVC_STATUS"
  exit 1
fi

echo "Q20 S1: PVC shared-pvc bound validation successful"
exit 0
