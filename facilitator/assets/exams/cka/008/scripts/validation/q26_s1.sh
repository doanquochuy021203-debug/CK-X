#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 26
ckx-node cka-c5-worker2 <<'NODE'
set -u
status=$(dpkg-query -W -f='${Status}' cri-dockerd 2>/dev/null || true)
[ "$status" = "install ok installed" ] || { echo "cri-dockerd package status is '${status:-missing}', not 'install ok installed'" >&2; exit 1; }
command -v cri-dockerd >/dev/null 2>&1 || { echo "cri-dockerd binary not found on PATH" >&2; exit 1; }
cri-dockerd --version >/dev/null 2>&1 || { echo "cri-dockerd --version failed" >&2; exit 1; }
exit 0
NODE
