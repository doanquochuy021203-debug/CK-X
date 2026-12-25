#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 26
ckx-node cka-c5-worker2 <<'NODE'
set -u
for unit in cri-docker.socket cri-docker.service; do
  [ "$(systemctl is-enabled "$unit" 2>/dev/null)" = "enabled" ] || { echo "$unit is not enabled" >&2; exit 1; }
  [ "$(systemctl is-active "$unit" 2>/dev/null)" = "active" ] || { echo "$unit is not active" >&2; exit 1; }
done
[ -S /run/cri-dockerd.sock ] || { echo "/run/cri-dockerd.sock socket does not exist" >&2; exit 1; }
crictl --runtime-endpoint unix:///run/cri-dockerd.sock version >/dev/null 2>&1 || { echo "crictl handshake against unix:///run/cri-dockerd.sock failed" >&2; exit 1; }
exit 0
NODE
