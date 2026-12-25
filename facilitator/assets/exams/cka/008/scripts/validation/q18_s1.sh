#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 18
ckx-node cka-c5-control-plane <<'NODE'
set -u
# Paired positive check: Docker Engine must be running and enabled on cka-c5-control-plane.
[ "$(systemctl is-active docker.service 2>/dev/null)" = "active" ] || { echo "docker.service is not active" >&2; exit 1; }
[ "$(systemctl is-enabled docker.service 2>/dev/null)" = "enabled" ] || { echo "docker.service is not enabled" >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "docker info failed" >&2; exit 1; }

# Kernel modules loaded or built-in, and persisted under /etc/modules-load.d/.
# KIND shares its host kernel. Built-in support is visible through procfs
# even when the node has no matching /lib/modules tree or lsmod entry.
grep -qw overlay /proc/filesystems || { echo "overlay filesystem support unavailable" >&2; exit 1; }
[ -r /proc/sys/net/bridge/bridge-nf-call-iptables ] || { echo "bridge netfilter unavailable" >&2; exit 1; }
for m in overlay br_netfilter; do
  grep -Eq "^[[:space:]]*${m}[[:space:]]*$" /etc/modules-load.d/*.conf 2>/dev/null || { echo "module $m is not persisted under /etc/modules-load.d/" >&2; exit 1; }
done

# Runtime and persisted sysctl settings.
[ "$(sysctl -n net.bridge.bridge-nf-call-iptables 2>/dev/null)" = "1" ] || { echo "net.bridge.bridge-nf-call-iptables is not 1" >&2; exit 1; }
[ "$(sysctl -n net.ipv4.ip_forward 2>/dev/null)" = "1" ] || { echo "net.ipv4.ip_forward is not 1" >&2; exit 1; }
grep -Eq '^[[:space:]]*net\.bridge\.bridge-nf-call-iptables[[:space:]]*=[[:space:]]*1([[:space:]]|$)' /etc/sysctl.d/*.conf 2>/dev/null || { echo "bridge-nf-call-iptables not persisted under /etc/sysctl.d/" >&2; exit 1; }
grep -Eq '^[[:space:]]*net\.ipv4\.ip_forward[[:space:]]*=[[:space:]]*1([[:space:]]|$)' /etc/sysctl.d/*.conf 2>/dev/null || { echo "ip_forward not persisted under /etc/sysctl.d/" >&2; exit 1; }
if [ -e /proc/sys/net/ipv6/conf/all/forwarding ]; then
  [ "$(sysctl -n net.ipv6.conf.all.forwarding 2>/dev/null)" = "1" ] || { echo "net.ipv6.conf.all.forwarding is not 1" >&2; exit 1; }
  grep -Eq '^[[:space:]]*net\.ipv6\.conf\.all\.forwarding[[:space:]]*=[[:space:]]*1([[:space:]]|$)' /etc/sysctl.d/*.conf 2>/dev/null || { echo "ipv6 forwarding not persisted under /etc/sysctl.d/" >&2; exit 1; }
fi
exit 0
NODE
