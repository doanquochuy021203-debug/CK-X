#!/usr/bin/env bash
set -u
# Q17 s2: Pod report-viewer is Ready, mounts reports-claim at /reports and reads the marker from summary.txt.
k() { kubectl --context cka-c1 -n reports-lab "$@"; }
marker=$(kubectl --context cka-c1 -n kube-system get configmap ckx-q17 -o jsonpath='{.data.marker}' 2>/dev/null) || exit 1
[ -n "$marker" ] || exit 1
vol=$(k get pod report-viewer -o jsonpath='{.spec.volumes[?(@.persistentVolumeClaim.claimName=="reports-claim")].name}' 2>/dev/null | awk '{print $1}')
[ -n "$vol" ] || { echo 'Pod report-viewer does not use PVC reports-claim' >&2; exit 1; }
k get pod report-viewer -o jsonpath="{range .spec.containers[*]}{range .volumeMounts[?(@.name==\"$vol\")]}{.mountPath}{\"\n\"}{end}{end}" | grep -qx /reports || { echo 'PVC reports-claim not mounted at /reports' >&2; exit 1; }
k wait --for=condition=Ready pod/report-viewer --timeout=60s >/dev/null 2>&1 || { echo 'Pod report-viewer not Ready' >&2; exit 1; }
timeout 20 kubectl --context cka-c1 -n reports-lab exec report-viewer -- cat /reports/summary.txt 2>/dev/null | grep -qxF "$marker" || { echo 'marker not found in /reports/summary.txt' >&2; exit 1; }
exit 0
