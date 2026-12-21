#!/usr/bin/env bash
set -u
# Q16 s2: Pod archive-reader Ready, mounts PVC archive-claim at /archive and reads the original data.
k() { kubectl --context cka-c1 -n storage-lab "$@"; }
marker=$(kubectl --context cka-c1 -n kube-system get configmap ckx-q16 -o jsonpath='{.data.marker}' 2>/dev/null) || exit 1
[ -n "$marker" ] || exit 1
vol=$(k get pod archive-reader -o jsonpath='{.spec.volumes[?(@.persistentVolumeClaim.claimName=="archive-claim")].name}' 2>/dev/null | awk '{print $1}')
[ -n "$vol" ] || { echo 'Pod archive-reader does not use PVC archive-claim' >&2; exit 1; }
k get pod archive-reader -o jsonpath="{range .spec.containers[*]}{range .volumeMounts[?(@.name==\"$vol\")]}{.mountPath}{\"\n\"}{end}{end}" | grep -qx /archive || { echo 'PVC not mounted at /archive' >&2; exit 1; }
k wait --for=condition=Ready pod/archive-reader --timeout=60s >/dev/null 2>&1 || { echo 'Pod archive-reader not Ready' >&2; exit 1; }
timeout 20 kubectl --context cka-c1 -n storage-lab exec archive-reader -- cat /archive/report.txt 2>/dev/null | grep -qxF "$marker" || { echo 'marker not found in /archive/report.txt' >&2; exit 1; }
exit 0
