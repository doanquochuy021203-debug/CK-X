#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n db get sts redis-cluster -o json | check 'any(.spec.volumeClaimTemplates[]; .metadata.name=="data" and .spec.storageClassName=="standard" and .spec.resources.requests.storage=="10Gi" and .spec.accessModes==["ReadWriteOnce"])'
for i in 0 1 2; do
  pod=redis-cluster-$i
  claim=data-$pod
  k -n db get pvc "$claim" -o json | check '.status.phase=="Bound" and .status.capacity.storage=="10Gi" and .spec.storageClassName=="standard"'
  k -n db get pod "$pod" -o json | check --arg claim "$claim" '
    any(.spec.volumes[]; .name=="data" and .persistentVolumeClaim.claimName==$claim) and
    any(.spec.containers[]; .image=="redis:7.4-alpine" and any(.volumeMounts[]; .name=="data" and .mountPath=="/data"))'
  k -n db exec "$pod" -- test -w /data
done
