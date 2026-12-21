#!/usr/bin/env bash
set -u
# Q16 s1: PVC archive-claim Bound to the original archive-pv (same uid), PV still Retain.
kc() { kubectl --context cka-c1 "$@"; }
want=$(kc -n kube-system get configmap ckx-q16 -o jsonpath='{.data.pvUid}' 2>/dev/null) || exit 1
[ -n "$want" ] || exit 1
pvc=$(kc -n storage-lab get pvc archive-claim -o jsonpath='{.status.phase}|{.spec.volumeName}|{.spec.storageClassName}|{.spec.accessModes[0]}|{.spec.resources.requests.storage}' 2>/dev/null) || { echo 'PVC archive-claim not found' >&2; exit 1; }
[ "$pvc" = 'Bound|archive-pv|manual|ReadWriteOnce|1Gi' ] || { echo "PVC is '$pvc'" >&2; exit 1; }
pv=$(kc get pv archive-pv -o jsonpath='{.metadata.uid}|{.spec.persistentVolumeReclaimPolicy}|{.status.phase}|{.spec.claimRef.namespace}/{.spec.claimRef.name}' 2>/dev/null) || exit 1
[ "$pv" = "$want|Retain|Bound|storage-lab/archive-claim" ] || { echo "PV is '$pv' (expected uid $want)" >&2; exit 1; }
exit 0
