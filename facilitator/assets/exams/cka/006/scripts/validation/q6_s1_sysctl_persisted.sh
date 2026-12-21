#!/usr/bin/env bash
set -u
# Both kernel parameters must be active now and persisted in /etc/sysctl.d/k8s.conf on cka-c2-worker2.
ckx-node cka-c2-worker2 <<'NODE'
set -u
f=/etc/sysctl.d/k8s.conf
for key in net.ipv4.ip_forward net.bridge.bridge-nf-call-iptables; do
  [ "$(sysctl -n "$key" 2>/dev/null)" = 1 ] || { echo "$key is not 1" >&2; exit 1; }
  [ -f "$f" ] && awk -F= -v k="$key" '{ gsub(/[[:space:]]/, ""); if ($1 == k && $2 == "1") found = 1 } END { exit !found }' "$f"     || { echo "$key = 1 is not persisted in $f" >&2; exit 1; }
done
exit 0
NODE
