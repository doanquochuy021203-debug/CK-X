#!/bin/bash
set -e

# Q10 S3: Kiểm tra Pod secret-consumer mount secret app-credentials tại /etc/credentials

kubectl --context k3d-cluster get pod secret-consumer -n secret-ns || {
  echo "Pod secret-consumer not found in namespace secret-ns"
  exit 1
}

# Kiểm tra volume dùng secret app-credentials
VOLUME_SECRET=$(kubectl --context k3d-cluster get pod secret-consumer -n secret-ns -o jsonpath='{.spec.volumes[*].secret.secretName}')
if ! echo "$VOLUME_SECRET" | grep -q "app-credentials"; then
  echo "Pod secret-consumer does not have volume using secret 'app-credentials'. Got: $VOLUME_SECRET"
  exit 1
fi

# Kiểm tra mountPath tại /etc/credentials
MOUNT_PATHS=$(kubectl --context k3d-cluster get pod secret-consumer -n secret-ns -o jsonpath='{.spec.containers[0].volumeMounts[*].mountPath}')
if ! echo "$MOUNT_PATHS" | grep -q "/etc/credentials"; then
  echo "Pod secret-consumer does not mount volume at /etc/credentials. Got: $MOUNT_PATHS"
  exit 1
fi

kubectl --context k3d-cluster exec -n secret-ns secret-consumer -- sh -c 'test -s /etc/credentials/username && test -s /etc/credentials/password && test -s /etc/credentials/api-key'

echo "Q10 S3: Secret volume files validated in the running pod"
exit 0
