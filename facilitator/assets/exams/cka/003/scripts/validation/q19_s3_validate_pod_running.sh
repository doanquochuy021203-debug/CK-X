#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q19 S3: Verify pod retain-pod is Running and mounts PVC retain-pvc at /data
kubectl get pod retain-pod -n storage-retain >/dev/null || {
    echo "Pod retain-pod not found in namespace storage-retain" >&2
    exit 1
}

POD_STATUS=$(kubectl get pod retain-pod -n storage-retain -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$POD_STATUS" != "True" ]]; then
    echo "Pod retain-pod is not Ready. Ready condition: $POD_STATUS" >&2
    exit 1
fi

MOUNT_NAME=$(kubectl get pod retain-pod -n storage-retain -o jsonpath='{.spec.containers[0].volumeMounts[?(@.mountPath=="/data")].name}')
if [[ -z "$MOUNT_NAME" ]]; then
    echo "Pod retain-pod does not mount any volume at /data" >&2
    exit 1
fi

CLAIM=$(kubectl get pod retain-pod -n storage-retain -o jsonpath="{.spec.volumes[?(@.name==\"$MOUNT_NAME\")].persistentVolumeClaim.claimName}")
if [[ "$CLAIM" != "retain-pvc" ]]; then
    echo "Volume '$MOUNT_NAME' mounted at /data does not reference PVC 'retain-pvc' (got '$CLAIM')" >&2
    exit 1
fi

echo "Pod retain-pod is Running with PVC retain-pvc mounted at /data - validation successful"
exit 0
