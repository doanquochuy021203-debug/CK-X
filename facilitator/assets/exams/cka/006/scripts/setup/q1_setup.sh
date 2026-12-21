#!/usr/bin/env bash
set -u
node=cka-c2-worker
# Back up the kubelet config once, restore it, then point the CRI endpoint at a socket that does not exist.
ckx-node "$node" <<'NODE' || exit 1
set -u
orig=/etc/kubernetes/.ckx-orig/kubelet-config.yaml
cfg=/var/lib/kubelet/config.yaml
mkdir -p /etc/kubernetes/.ckx-orig || exit 1
[ -f "$orig" ] || cp -p "$cfg" "$orig" || exit 1
cp "$orig" "$cfg" || exit 1
grep -q '^containerRuntimeEndpoint:' "$cfg" || { echo "no containerRuntimeEndpoint in $cfg" >&2; exit 1; }
sed -i 's#^containerRuntimeEndpoint:.*#containerRuntimeEndpoint: unix:///run/containerd/containerd-ckx.sock#' "$cfg" || exit 1
grep -qx 'containerRuntimeEndpoint: unix:///run/containerd/containerd-ckx.sock' "$cfg" || exit 1
systemctl enable kubelet >/dev/null 2>&1
systemctl restart kubelet
exit 0
NODE
# The node stays Ready for about 40 s after kubelet stops posting status; wait until the API marks it NotReady.
for _ in $(seq 1 50); do
  ready=$(kubectl --context cka-c2 get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [ "$ready" != True ]; then exit 0; fi
  sleep 3
done
echo "Timed out waiting for $node to become NotReady" >&2
exit 1
