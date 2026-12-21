#!/usr/bin/env bash
set -u
# Q17 s1: PVC reports-claim is Bound to reports-pv; the PV is the original object (same uid) with an unchanged spec
# (capacity, access modes, class, hostPath, labels, node affinity, reclaim policy, volume mode).
kc() { kubectl --context cka-c1 "$@"; }
want=$(kc -n kube-system get configmap ckx-q17 -o jsonpath='{.data.pvUid}|{.data.pvSpecHash}' 2>/dev/null) || exit 1
IFS='|' read -r wuid whash <<<"$want"
if [ -z "$wuid" ] || [ -z "$whash" ]; then echo 'setup record kube-system/ckx-q17 missing' >&2; exit 1; fi
pvc=$(kc -n reports-lab get pvc reports-claim -o jsonpath='{.status.phase}|{.spec.volumeName}' 2>/dev/null) || { echo 'PVC reports-claim not found' >&2; exit 1; }
[ "$pvc" = 'Bound|reports-pv' ] || { echo "PVC reports-claim is '$pvc' (expected Bound|reports-pv)" >&2; exit 1; }
pv=$(kc get pv reports-pv -o jsonpath='{.metadata.uid}|{.status.phase}|{.spec.claimRef.namespace}/{.spec.claimRef.name}' 2>/dev/null) || { echo 'PV reports-pv not found' >&2; exit 1; }
[ "$pv" = "$wuid|Bound|reports-lab/reports-claim" ] || { echo "PV is '$pv' (expected uid $wuid, Bound to reports-lab/reports-claim)" >&2; exit 1; }
h=$(kc get pv reports-pv -o json | jq -S -c '{capacity: .spec.capacity, accessModes: .spec.accessModes, storageClassName: .spec.storageClassName, hostPath: .spec.hostPath, labels: .metadata.labels, nodeAffinity: .spec.nodeAffinity, reclaim: .spec.persistentVolumeReclaimPolicy, volumeMode: .spec.volumeMode}' | sha256sum | awk '{print $1}')
[ "$h" = "$whash" ] || { echo 'the spec or labels of reports-pv were changed' >&2; exit 1; }
exit 0
