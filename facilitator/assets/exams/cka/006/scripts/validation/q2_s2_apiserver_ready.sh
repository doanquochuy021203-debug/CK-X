#!/usr/bin/env bash
set -u
ctx=cka-c3
# Fail fast: the API cannot recover while the manifest still points at a port etcd does not serve clients on.
flag=$(ckx-node cka-c3-control-plane cat /etc/kubernetes/manifests/kube-apiserver.yaml 2>/dev/null | grep -o -- '--etcd-servers=[^ "]*' | head -n 1 | tr -d '\r')
case "$flag" in
  --etcd-servers=*:2379) ;;
  *) echo "kube-apiserver manifest uses $flag" >&2; exit 1 ;;
esac
out=
for _ in $(seq 1 30); do
  out=$(kubectl --context "$ctx" --request-timeout=5s get --raw /readyz 2>/dev/null || true)
  [ "$out" = ok ] && break
  sleep 3
done
[ "$out" = ok ] || { echo 'cka-c3 /readyz is not ok' >&2; exit 1; }
# The kube-apiserver pod must be Ready and keep the same container for 30 s. Right after the manifest is restored the
# kubelet may replace the container once, so a restart only resets the 30 s window (overall limit 120 s).
state() { kubectl --context "$ctx" --request-timeout=5s -n kube-system get pod -l component=kube-apiserver -o jsonpath='{.items[0].status.containerStatuses[0].ready} {.items[0].status.containerStatuses[0].containerID} {.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || true; }
first='' stable=0
for _ in $(seq 1 24); do
  cur=$(state)
  case "$cur" in
    true\ *) if [ "$cur" = "$first" ]; then stable=$((stable + 5)); else first=$cur stable=0; fi ;;
    *) first='' stable=0 ;;
  esac
  [ "$stable" -ge 30 ] && break
  sleep 5
done
[ "$stable" -ge 30 ] || { echo "kube-apiserver pod did not stay Ready with the same container for 30 s (last: $(state))" >&2; exit 1; }
[ "$(kubectl --context "$ctx" --request-timeout=5s get --raw /readyz 2>/dev/null)" = ok ]
