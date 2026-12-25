#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 26
worker=cka-c5-worker2
ckx-node "$worker" <<'NODE'
set -u
if [ -f /etc/kubernetes/.ckx-orig/q26/containerd.sha256 ]; then
  sha256sum -c /etc/kubernetes/.ckx-orig/q26/containerd.sha256 >/dev/null 2>&1 || { echo "/usr/local/bin/containerd was modified" >&2; exit 1; }
fi
[ "$(systemctl is-active kubelet 2>/dev/null)" = "active" ] || { echo "kubelet on cka-c5-worker2 is not active" >&2; exit 1; }
found_cfg=0
if grep -qs 'cri-dockerd\.sock' /var/lib/kubelet/kubeadm-flags.env /var/lib/kubelet/config.yaml; then
  found_cfg=1
fi
kpid=$(systemctl show -p MainPID --value kubelet 2>/dev/null || true)
if [ -n "$kpid" ] && [ "$kpid" != "0" ] && [ -r "/proc/$kpid/cmdline" ]; then
  if tr '\0' ' ' < "/proc/$kpid/cmdline" | grep -q 'cri-dockerd\.sock'; then
    found_cfg=1
  fi
fi
[ "$found_cfg" = "1" ] || { echo "kubelet on cka-c5-worker2 is not configured to use cri-dockerd.sock" >&2; exit 1; }
exit 0
NODE
for other in cka-c5-control-plane cka-c5-worker; do
  ort=$(k get node "$other" -o jsonpath='{.status.nodeInfo.containerRuntimeVersion}' 2>/dev/null || true)
  [[ $ort == containerd://* ]] || { echo "$other runtime is '${ort:-missing}', expected containerd://" >&2; exit 1; }
done
deadline=$((SECONDS + 90))
until k get node "$worker" -o json 2>/dev/null | jq -e '
  (.status.nodeInfo.containerRuntimeVersion | startswith("docker://")) and
  any(.status.conditions[]?; .type == "Ready" and .status == "True")
' >/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "$worker is not Ready running on docker://" >&2
    exit 1
  fi
  sleep 5
done
