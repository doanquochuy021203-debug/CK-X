#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 18
ckx-node cka-c5-control-plane <<'NODE'
set -u
[ -S /run/cri-dockerd.sock ] || { echo "/run/cri-dockerd.sock socket does not exist" >&2; exit 1; }
crictl --runtime-endpoint unix:///run/cri-dockerd.sock version >/dev/null 2>&1 || { echo "crictl handshake against unix:///run/cri-dockerd.sock failed" >&2; exit 1; }
[ "$(systemctl is-active containerd.service 2>/dev/null)" = "active" ] || { echo "system containerd.service is not active" >&2; exit 1; }
[ "$(systemctl is-active kubelet.service 2>/dev/null)" = "active" ] || { echo "kubelet.service is not active" >&2; exit 1; }
if [ -f /etc/kubernetes/.ckx-orig/q18-containerd.sha256 ]; then
  sha256sum -c /etc/kubernetes/.ckx-orig/q18-containerd.sha256 >/dev/null 2>&1 || { echo "/usr/local/bin/containerd was modified" >&2; exit 1; }
fi
if grep -qs 'cri-dockerd\.sock' /var/lib/kubelet/kubeadm-flags.env /var/lib/kubelet/config.yaml; then
  echo "kubelet configuration on cka-c5-control-plane was modified to use cri-dockerd" >&2
  exit 1
fi
kpid=$(systemctl show -p MainPID --value kubelet 2>/dev/null || true)
if [ -n "$kpid" ] && [ "$kpid" != "0" ] && [ -r "/proc/$kpid/cmdline" ]; then
  if tr '\0' ' ' < "/proc/$kpid/cmdline" | grep -q 'cri-dockerd\.sock'; then
    echo "running kubelet process on cka-c5-control-plane uses cri-dockerd" >&2
    exit 1
  fi
fi
exit 0
NODE
node_json=$(k get node cka-c5-control-plane -o json)
printf '%s' "$node_json" | jq -e '
  any(.status.conditions[]?; .type == "Ready" and .status == "True") and
  (.status.nodeInfo.containerRuntimeVersion | startswith("containerd://"))
' >/dev/null || { echo "cka-c5-control-plane is not Ready on containerd://" >&2; exit 1; }
