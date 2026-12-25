#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 26
ckx-node cka-c5-worker2 <<'NODE'
set -u
# Paired positive check: cri-dockerd must be installed so untouched KIND fails.
status=$(dpkg-query -W -f='${Status}' cri-dockerd 2>/dev/null || true)
[ "$status" = "install ok installed" ] || { echo "cri-dockerd package is not installed" >&2; exit 1; }

# KIND shares its host kernel. Built-in support is visible through procfs
# even when the node has no matching /lib/modules tree or lsmod entry.
grep -qw overlay /proc/filesystems || { echo "overlay filesystem support unavailable" >&2; exit 1; }
[ -r /proc/sys/net/bridge/bridge-nf-call-iptables ] || { echo "bridge netfilter unavailable" >&2; exit 1; }
for m in overlay br_netfilter; do
  grep -Eq "^[[:space:]]*${m}[[:space:]]*$" /etc/modules-load.d/*.conf 2>/dev/null || { echo "module $m is not persisted under /etc/modules-load.d/" >&2; exit 1; }
done

[ "$(sysctl -n net.ipv4.ip_forward 2>/dev/null)" = "1" ] || { echo "net.ipv4.ip_forward is not 1" >&2; exit 1; }
[ "$(sysctl -n net.bridge.bridge-nf-call-iptables 2>/dev/null)" = "1" ] || { echo "net.bridge.bridge-nf-call-iptables is not 1" >&2; exit 1; }
grep -Eq '^[[:space:]]*net\.ipv4\.ip_forward[[:space:]]*=[[:space:]]*1([[:space:]]|$)' /etc/sysctl.d/*.conf 2>/dev/null || { echo "ip_forward not persisted under /etc/sysctl.d/" >&2; exit 1; }
grep -Eq '^[[:space:]]*net\.bridge\.bridge-nf-call-iptables[[:space:]]*=[[:space:]]*1([[:space:]]|$)' /etc/sysctl.d/*.conf 2>/dev/null || { echo "bridge-nf-call-iptables not persisted under /etc/sysctl.d/" >&2; exit 1; }
exit 0
NODE
