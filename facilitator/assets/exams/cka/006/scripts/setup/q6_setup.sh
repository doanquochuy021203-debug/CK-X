#!/usr/bin/env bash
set -u
ctx=cka-c2
worker=cka-c2-worker2
k() { kubectl --context "$ctx" "$@"; }
# Reset the node (works whether it is still joined or was already reset) and undo the kernel prerequisites.
ckx-node "$worker" <<'NODE' || exit 1
set -u
kubeadm reset -f >/dev/null 2>&1 || { echo 'kubeadm reset failed' >&2; exit 1; }
systemctl stop kubelet >/dev/null 2>&1
rm -f /etc/sysctl.d/*k8s* /etc/sysctl.d/*kubernetes*
for f in /etc/sysctl.conf /etc/sysctl.d/*.conf; do
  [ -f "$f" ] || continue
  sed -i --follow-symlinks -E '/^[[:space:]]*net\.(ipv4\.ip_forward|bridge\.bridge-nf-call-iptables)[[:space:]]*=/d' "$f"
done
sysctl -w net.ipv4.ip_forward=0 >/dev/null || exit 1
sysctl -w net.bridge.bridge-nf-call-iptables=0 >/dev/null || exit 1
[ ! -f /etc/kubernetes/kubelet.conf ] || exit 1
NODE
k delete node "$worker" --ignore-not-found=true --wait=true --timeout=60s >/dev/null 2>&1 || exit 1
# Remove every bootstrap token, so the candidate has to create one.
k -n kube-system delete secret --field-selector type=bootstrap.kubernetes.io/token --ignore-not-found=true >/dev/null || exit 1
# Record when this setup ran (API server clock) for the "token created after setup" check.
k -n kube-system delete configmap ckx-q6 --ignore-not-found=true >/dev/null || exit 1
k -n kube-system create configmap ckx-q6 --from-literal=setupEpoch="$(date +%s)" >/dev/null || exit 1
exit 0
