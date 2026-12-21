#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
# Fail fast: the controller-manager exits once it becomes leader while --root-ca-file names a missing file.
ca=$(ckx-node "$node" cat /etc/kubernetes/manifests/kube-controller-manager.yaml 2>/dev/null | grep -o -- '--root-ca-file=[^ "]*' | head -n 1)
ca=${ca#--root-ca-file=}
[ -n "$ca" ] || { echo 'kube-controller-manager manifest has no --root-ca-file flag' >&2; exit 1; }
ckx-node "$node" test -f "$ca" || { echo "kube-controller-manager --root-ca-file points at a missing file: $ca" >&2; exit 1; }
# The broken controller-manager passes its health check for a few seconds, then exits once it becomes leader,
# so require the same container to stay Ready for 45 s without restarting.
state() { kubectl --context cka-c2 -n kube-system get pod -l component=kube-controller-manager -o jsonpath='{.items[0].status.containerStatuses[0].ready} {.items[0].status.containerStatuses[0].containerID} {.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || true; }
for _ in $(seq 1 45); do
  first=$(state)
  case "$first" in true\ *) break ;; esac
  sleep 2
done
case "$first" in true\ *) ;; *) echo 'kube-controller-manager did not become Ready' >&2; exit 1 ;; esac
for _ in $(seq 1 9); do
  sleep 5
  [ "$(state)" = "$first" ] || { echo "kube-controller-manager restarted or lost readiness: $first -> $(state)" >&2; exit 1; }
done
exit 0
