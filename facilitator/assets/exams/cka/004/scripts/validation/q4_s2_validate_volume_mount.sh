#!/bin/bash
set -e

# Q4 S2: Kiểm tra Pod tls-pod mount secret exam-tls tại /etc/tls

kubectl --context k3d-cluster get pod tls-pod -n tls-ns || {
  echo "Pod tls-pod not found in namespace tls-ns"
  exit 1
}

# Kiểm tra volume dùng secret exam-tls
VOLUME_SECRET=$(kubectl --context k3d-cluster get pod tls-pod -n tls-ns -o jsonpath='{.spec.volumes[*].secret.secretName}')
if ! echo "$VOLUME_SECRET" | grep -q "exam-tls"; then
  echo "Pod tls-pod does not have a volume using secret 'exam-tls'. Got: $VOLUME_SECRET"
  exit 1
fi

# Kiểm tra volumeMount tại /etc/tls
MOUNT_PATH=$(kubectl --context k3d-cluster get pod tls-pod -n tls-ns -o jsonpath='{.spec.containers[0].volumeMounts[*].mountPath}')
if ! echo "$MOUNT_PATH" | grep -q "/etc/tls"; then
  echo "Pod tls-pod does not mount volume at /etc/tls. Got mounts: $MOUNT_PATH"
  exit 1
fi

kubectl --context k3d-cluster exec -n tls-ns tls-pod -- sh -c 'test -s /etc/tls/tls.crt && test -s /etc/tls/tls.key'

echo "Q4 S2: Pod tls-pod volume mount validation successful"
exit 0
