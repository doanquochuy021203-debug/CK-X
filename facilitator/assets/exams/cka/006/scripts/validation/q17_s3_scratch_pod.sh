#!/usr/bin/env bash
set -u
# Q17 s3: Pod scratch-user Ready with PVC scratch mounted at /scratch.
k() { kubectl --context cka-c1 -n sc-lab "$@"; }
vol=$(k get pod scratch-user -o jsonpath='{.spec.volumes[?(@.persistentVolumeClaim.claimName=="scratch")].name}' 2>/dev/null | awk '{print $1}')
[ -n "$vol" ] || { echo 'Pod scratch-user does not use PVC scratch' >&2; exit 1; }
k get pod scratch-user -o jsonpath="{range .spec.containers[*]}{range .volumeMounts[?(@.name==\"$vol\")]}{.mountPath}{\"\n\"}{end}{end}" | grep -qx /scratch || { echo 'PVC scratch not mounted at /scratch' >&2; exit 1; }
k wait --for=condition=Ready pod/scratch-user --timeout=60s >/dev/null 2>&1 || { echo 'Pod scratch-user not Ready' >&2; exit 1; }
exit 0
