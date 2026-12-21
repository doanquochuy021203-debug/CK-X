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
# The kube-apiserver pod must be Ready and keep the same container without restarting for 30 s.
state() { kubectl --context "$ctx" --request-timeout=5s -n kube-system get pod -l component=kube-apiserver -o jsonpath='{.items[0].status.containerStatuses[0].ready} {.items[0].status.containerStatuses[0].containerID} {.items[0].status.containerStatuses[0].restartCount}' 2>/dev/null || true; }
first=
for _ in $(seq 1 20); do
  first=$(state)
  case "$first" in true\ *) break ;; esac
  sleep 3
done
case "$first" in true\ *) ;; *) echo 'kube-apiserver pod is not Ready' >&2; exit 1 ;; esac
for _ in $(seq 1 6); do
  sleep 5
  [ "$(state)" = "$first" ] || { echo "kube-apiserver restarted or lost readiness: $first -> $(state)" >&2; exit 1; }
done
[ "$(kubectl --context "$ctx" --request-timeout=5s get --raw /readyz 2>/dev/null)" = ok ]
