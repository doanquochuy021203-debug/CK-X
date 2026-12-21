#!/usr/bin/env bash
set -u
# Q16 s2: PVC ledger-data (single-writer, only ReadWriteOncePod, 256Mi) is Bound and Pod writer mounts it at /data and is Ready.
k() { kubectl --context cka-c1 -n rwop-lab "$@"; }
pvc=$(k get pvc ledger-data -o jsonpath='{.spec.storageClassName}|{.spec.accessModes[*]}|{.spec.resources.requests.storage}' 2>/dev/null) || { echo 'PVC ledger-data not found' >&2; exit 1; }
[ "$pvc" = 'single-writer|ReadWriteOncePod|256Mi' ] || { echo "PVC is '$pvc'" >&2; exit 1; }
vol=$(k get pod writer -o jsonpath='{.spec.volumes[?(@.persistentVolumeClaim.claimName=="ledger-data")].name}' 2>/dev/null | awk '{print $1}')
[ -n "$vol" ] || { echo 'Pod writer does not use PVC ledger-data' >&2; exit 1; }
k get pod writer -o jsonpath="{range .spec.containers[*]}{range .volumeMounts[?(@.name==\"$vol\")]}{.mountPath}{\"\n\"}{end}{end}" | grep -qx /data || { echo 'PVC ledger-data not mounted at /data' >&2; exit 1; }
k wait --for=condition=Ready pod/writer --timeout=60s >/dev/null 2>&1 || { echo 'Pod writer not Ready' >&2; exit 1; }
phase=$(k get pvc ledger-data -o jsonpath='{.status.phase}|{.status.accessModes[*]}')
[ "$phase" = 'Bound|ReadWriteOncePod' ] || { echo "PVC status is '$phase'" >&2; exit 1; }
exit 0
