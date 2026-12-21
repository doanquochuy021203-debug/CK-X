#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q19 S2: Verify PVC retain-pvc is Bound to PV retain-pv
kubectl get persistentvolumeclaim retain-pvc -n storage-retain >/dev/null || {
    echo "PVC retain-pvc not found in namespace storage-retain" >&2
    exit 1
}

PVC_STATUS=$(kubectl get persistentvolumeclaim retain-pvc -n storage-retain -o jsonpath='{.status.phase}')
if [[ "$PVC_STATUS" != "Bound" ]]; then
    echo "PVC retain-pvc is not Bound. Current status: $PVC_STATUS" >&2
    exit 1
fi

VOLUME_NAME=$(kubectl get persistentvolumeclaim retain-pvc -n storage-retain -o jsonpath='{.spec.volumeName}')
if [[ "$VOLUME_NAME" != "retain-pv" ]]; then
    echo "PVC retain-pvc is bound to '$VOLUME_NAME', expected 'retain-pv'" >&2
    exit 1
fi

echo "PVC retain-pvc is Bound to retain-pv - validation successful"
exit 0
