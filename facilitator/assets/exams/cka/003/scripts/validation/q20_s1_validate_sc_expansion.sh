#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q20 S1: Kiểm tra StorageClass expandable-sc có allowVolumeExpansion=true
kubectl get storageclass expandable-sc || {
    echo "StorageClass expandable-sc not found"
    exit 1
}

ALLOW_EXPANSION=$(kubectl get storageclass expandable-sc -o jsonpath='{.allowVolumeExpansion}')
if [[ "$ALLOW_EXPANSION" != "true" ]]; then
    echo "StorageClass expandable-sc does not have allowVolumeExpansion=true. Got: $ALLOW_EXPANSION"
    exit 1
fi

echo "StorageClass expandable-sc has allowVolumeExpansion=true - validation successful"
exit 0
