#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 10
reset_work
ckx-node cka-c1-worker <<'NODE' || echo "warning: could not clean static-web manifest on cka-c1-worker" >&2
set -u
spath=$(grep -v '^[[:space:]]*#' /var/lib/kubelet/config.yaml 2>/dev/null | sed -n 's/^[[:space:]]*staticPodPath:[[:space:]]*\([^#]*\).*/\1/p' | head -n 1 | tr -d '"'\'' \r')
[ -n "$spath" ] || spath=/etc/kubernetes/manifests
rm -f "$spath/static-web.yaml" "$spath/static-web.yml"
if [ -d "$spath" ]; then
  for f in "$spath"/*.yaml "$spath"/*.yml; do
    [ -f "$f" ] || continue
    if grep -Eq "^[[:space:]]*name:[[:space:]]*[\"']?static-web[\"']?[[:space:]]*$" "$f"; then
      rm -f "$f"
    fi
  done
fi
NODE
for _ in $(seq 1 30); do
  if ! k -n default get pod static-web-cka-c1-worker >/dev/null 2>&1; then
    break
  fi
  sleep 2
done
