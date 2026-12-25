#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 18
ckx-node cka-c5-control-plane <<'NODE'
set -u
[ -x /usr/local/bin/cri-dockerd ] || { echo "/usr/local/bin/cri-dockerd missing or not executable" >&2; exit 1; }
/usr/local/bin/cri-dockerd --version >/dev/null 2>&1 || { echo "cri-dockerd --version failed" >&2; exit 1; }
for unit in cri-docker.socket cri-docker.service; do
  [ "$(systemctl is-enabled "$unit" 2>/dev/null)" = "enabled" ] || { echo "$unit is not enabled" >&2; exit 1; }
  [ "$(systemctl is-active "$unit" 2>/dev/null)" = "active" ] || { echo "$unit is not active" >&2; exit 1; }
done
exit 0
NODE
