#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
remove -n default pod storage-check
remove -n default pvc fast-ssd-claim
remove storageclass fast-ssd
k apply -f - <<'YAML'
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata: {name: fast-ssd}
provisioner: rancher.io/local-path
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Delete
YAML
rollout local-path-storage deployment/local-path-provisioner
