#!/usr/bin/env bash
set -u
ctx=cka-c2
cp=cka-c2-control-plane
# Cheap first: kubeadm and kubectl on the node are v1.37.0.
kubeadm=$(ckx-node "$cp" kubeadm version -o short 2>/dev/null | tr -d '\r' | tail -n 1)
[ "$kubeadm" = v1.37.0 ] || { echo "kubeadm on $cp is '$kubeadm', not v1.37.0" >&2; exit 1; }
ckx-node "$cp" kubectl version --client 2>/dev/null | tr -d '\r' | grep -qx 'Client Version: v1.37.0' \
  || { echo "kubectl on $cp is not v1.37.0" >&2; exit 1; }
# The kubelet reports its new version shortly after its restart: wait up to 60 s.
deadline=$((SECONDS + 60))
until [ "$(kubectl --context "$ctx" get node "$cp" -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null)" = v1.37.0 ]; do
  [ "$SECONDS" -lt "$deadline" ] || { echo "kubelet of $cp does not report v1.37.0" >&2; exit 1; }
  sleep 5
done
exit 0
