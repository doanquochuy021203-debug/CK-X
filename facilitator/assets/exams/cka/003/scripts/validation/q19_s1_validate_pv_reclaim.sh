#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q19 S1: Kiểm tra PV retain-pv có reclaimPolicy=Retain
kubectl get persistentvolume retain-pv || {
    echo "PersistentVolume retain-pv not found"
    exit 1
}

RECLAIM_POLICY=$(kubectl get persistentvolume retain-pv -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')
if [[ "$RECLAIM_POLICY" != "Retain" ]]; then
    echo "PV retain-pv has wrong reclaimPolicy. Expected 'Retain', got '$RECLAIM_POLICY'"
    exit 1
fi

echo "PV retain-pv exists with reclaimPolicy=Retain - validation successful"
exit 0
