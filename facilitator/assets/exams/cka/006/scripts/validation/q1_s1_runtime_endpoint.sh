#!/usr/bin/env bash
set -u
# kubelet must use the real containerd socket again, and the rest of the kubelet config must be unchanged
# (compared with the backup taken by the setup script before the fault was injected).
ckx-node cka-c2-worker <<'NODE'
set -u
orig=/etc/kubernetes/.ckx-orig/kubelet-config.yaml
cfg=/var/lib/kubelet/config.yaml
[ -f "$orig" ] && [ -f "$cfg" ] || { echo 'kubelet config or its backup is missing' >&2; exit 1; }
[ "$(grep -c '^containerRuntimeEndpoint:' "$cfg")" = 1 ] || { echo 'expected exactly one containerRuntimeEndpoint line' >&2; exit 1; }
value=$(sed -n 's/^containerRuntimeEndpoint:[[:space:]]*//p' "$cfg" | tr -d "\"' \t\r")
case "$value" in
  unix:///run/containerd/containerd.sock|unix:///var/run/containerd/containerd.sock) ;;
  *) echo "containerRuntimeEndpoint is $value" >&2; exit 1 ;;
esac
strip() { grep -v '^containerRuntimeEndpoint:' "$1" | sed 's/[[:space:]]*$//' | sed '/^$/d'; }
[ "$(strip "$orig")" = "$(strip "$cfg")" ] || { echo 'other kubelet settings were changed' >&2; exit 1; }
if grep -q -- 'container-runtime-endpoint' /var/lib/kubelet/kubeadm-flags.env /etc/default/kubelet 2>/dev/null; then
  echo 'a --container-runtime-endpoint flag was added' >&2; exit 1
fi
exit 0
NODE
