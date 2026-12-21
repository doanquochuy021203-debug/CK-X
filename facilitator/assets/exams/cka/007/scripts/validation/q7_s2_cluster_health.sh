#!/usr/bin/env bash
set -u
# The stray member must be gone (an unstarted learner is skipped by the health check, so this alone would pass
# before the fix) and every remaining member must report healthy.
ckx-node cka-c3-control-plane <<'NODE'
set -u
e() { ETCDCTL_API=3 etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key --command-timeout=10s "$@"; }
list=$(e member list -w simple) || { echo 'etcdctl member list failed' >&2; exit 1; }
[ "$(printf '%s\n' "$list" | grep -c .)" = 3 ] || { echo "expected 3 members, got: $list" >&2; exit 1; }
if printf '%s\n' "$list" | awk -F', ' '$2 != "started" || $6 != "false"' | grep -q .; then
  echo "a member is unstarted or a learner: $list" >&2; exit 1
fi
for _ in 1 2 3; do
  out=$(e endpoint health --cluster 2>&1) && [ "$(printf '%s\n' "$out" | grep -c 'is healthy')" = 3 ] && exit 0
  sleep 3
done
echo "endpoint health: $out" >&2
exit 1
NODE
