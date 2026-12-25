#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 26
reset_work
worker=cka-c5-worker2
ckx-node "$worker" <<'NODE' || { echo "error: Q26 setup failed on cka-c5-worker2" >&2; exit 1; }
set -u
[ -s /opt/cri/cri-dockerd.deb ] || { echo "error: required offline package /opt/cri/cri-dockerd.deb missing on cka-c5-worker2" >&2; exit 1; }
[ "$(systemctl is-active docker.service 2>/dev/null || true)" = "active" ] || { echo "error: prerequisite docker.service is not active on cka-c5-worker2" >&2; exit 1; }
mkdir -p /etc/kubernetes/.ckx-orig/q26
for f in /var/lib/kubelet/kubeadm-flags.env /var/lib/kubelet/config.yaml; do
  base=$(basename "$f")
  if [ -f "$f" ] && [ ! -f "/etc/kubernetes/.ckx-orig/q26/$base" ] && ! grep -q 'cri-dockerd\.sock' "$f"; then
    cp -p "$f" "/etc/kubernetes/.ckx-orig/q26/$base"
  fi
done
if [ ! -f /etc/kubernetes/.ckx-orig/q26/containerd.sha256 ] && [ -f /usr/local/bin/containerd ]; then
  sha256sum /usr/local/bin/containerd > /etc/kubernetes/.ckx-orig/q26/containerd.sha256
fi
restart=0
for f in /var/lib/kubelet/kubeadm-flags.env /var/lib/kubelet/config.yaml; do
  base=$(basename "$f")
  if [ -f "/etc/kubernetes/.ckx-orig/q26/$base" ] && ! cmp -s "/etc/kubernetes/.ckx-orig/q26/$base" "$f"; then
    cp -p "/etc/kubernetes/.ckx-orig/q26/$base" "$f"
    restart=1
  fi
done
systemctl stop cri-docker.service cri-docker.socket >/dev/null 2>&1 || true
systemctl disable cri-docker.service cri-docker.socket >/dev/null 2>&1 || true
if dpkg-query -W -f='${Status}' cri-dockerd 2>/dev/null | grep -q 'installed'; then
  dpkg -P cri-dockerd >/dev/null 2>&1 || dpkg -r cri-dockerd >/dev/null 2>&1 || true
fi
rm -f /run/cri-dockerd.sock /etc/modules-load.d/99-kubernetes-cri.conf /etc/sysctl.d/99-kubernetes-cri.conf
rm -rf /etc/systemd/system/cri-docker.service.d
systemctl daemon-reload >/dev/null 2>&1 || true
if [ "$restart" = "1" ] || [ "$(systemctl is-active kubelet 2>/dev/null)" != "active" ]; then
  systemctl restart kubelet >/dev/null 2>&1 || true
fi
exit 0
NODE
for _ in $(seq 1 30); do
  rt=$(k get node "$worker" -o jsonpath='{.status.nodeInfo.containerRuntimeVersion}' 2>/dev/null || true)
  rd=$(k get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [[ $rt == containerd://* ]] && [ "$rd" = "True" ]; then
    break
  fi
  sleep 3
done
exit 0
