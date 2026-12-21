#!/bin/bash
set -e

# Q20 S2: Kiểm tra Pod writer-pod Running và mount shared-pvc tại /data

kubectl --context k3d-cluster get pod writer-pod -n rwx-ns || {
  echo "Pod writer-pod not found in namespace rwx-ns"
  exit 1
}

READY_STATUS=$(kubectl --context k3d-cluster get pod writer-pod -n rwx-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$READY_STATUS" != "True" ]]; then
  echo "Pod writer-pod is not Ready. Ready='$READY_STATUS'"
  exit 1
fi

# Kiểm tra PVC mount
PVC_REF=$(kubectl --context k3d-cluster get pod writer-pod -n rwx-ns -o jsonpath='{.spec.volumes[*].persistentVolumeClaim.claimName}')
if ! echo "$PVC_REF" | grep -q "shared-pvc"; then
  echo "Pod writer-pod does not mount PVC 'shared-pvc'. Got: $PVC_REF"
  exit 1
fi

# Kiểm tra mountPath /data
MOUNT_PATH=$(kubectl --context k3d-cluster get pod writer-pod -n rwx-ns -o jsonpath='{.spec.containers[0].volumeMounts[*].mountPath}')
if ! echo "$MOUNT_PATH" | grep -q "/data"; then
  echo "Pod writer-pod does not mount volume at /data. Got: $MOUNT_PATH"
  exit 1
fi

kubectl --context k3d-cluster exec -n rwx-ns writer-pod -- sh -c 'for i in 1 2 3 4 5 6 7 8 9 10; do test "$(cat /data/output.txt 2>/dev/null)" = written && exit 0; sleep 1; done; exit 1'

echo "Q20 S2: Pod writer-pod running with PVC mount validation successful"
exit 0
