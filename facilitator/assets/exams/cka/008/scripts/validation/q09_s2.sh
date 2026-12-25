#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 09
cp=cka-c2-control-plane
kubeadm_ver=$(ckx-node "$cp" kubeadm version -o short 2>/dev/null | tr -d '\r' | tail -n 1 || true)
[ "$kubeadm_ver" = "v1.37.0" ] || { echo "kubeadm on $cp is '${kubeadm_ver:-missing}', not v1.37.0" >&2; exit 1; }
kubectl_ver=$(ckx-node "$cp" kubectl version --client 2>/dev/null | tr -d '\r' || true)
printf '%s\n' "$kubectl_ver" | grep -qx 'Client Version: v1.37.0' || { echo "kubectl on $cp is not v1.37.0" >&2; exit 1; }
kubelet_ver=$(ckx-node "$cp" kubelet --version 2>/dev/null | tr -d '\r' | tail -n 1 || true)
printf '%s\n' "$kubelet_ver" | grep -q 'v1\.37\.0' || { echo "kubelet binary on $cp is '${kubelet_ver:-missing}', not v1.37.0" >&2; exit 1; }
k_active=$(ckx-node "$cp" systemctl is-active kubelet 2>/dev/null | tr -d '\r' | tail -n 1 || true)
[ "$k_active" = "active" ] || { echo "kubelet service on $cp is '${k_active:-unknown}', not active" >&2; exit 1; }
deadline=$((SECONDS + 60))
until [ "$(k get node "$cp" -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null || true)" = "v1.37.0" ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "kubeletVersion reported by node $cp is not v1.37.0" >&2
    exit 1
  fi
  sleep 5
done
