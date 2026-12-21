#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
# Fail fast: the scheduler can only become Ready once its manifest points at a kubeconfig that exists on the node.
kc=$(ckx-node "$node" cat /etc/kubernetes/manifests/kube-scheduler.yaml 2>/dev/null | grep -o -- '--kubeconfig=[^ "]*' | head -n 1)
kc=${kc#--kubeconfig=}
[ -n "$kc" ] || { echo 'kube-scheduler manifest has no --kubeconfig flag' >&2; exit 1; }
ckx-node "$node" test -f "$kc" || { echo "kube-scheduler --kubeconfig points at a missing file: $kc" >&2; exit 1; }
for _ in $(seq 1 60); do
  ready=$(kubectl --context cka-c2 -n kube-system get pod -l component=kube-scheduler -o jsonpath='{.items[0].status.containerStatuses[0].ready}' 2>/dev/null || true)
  if [ "$ready" = true ]; then exit 0; fi
  sleep 2
done
echo 'kube-scheduler did not become Running and Ready' >&2
exit 1
