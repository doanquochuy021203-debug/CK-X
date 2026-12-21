#!/usr/bin/env bash
set -u
# The etcd cluster must have exactly the three control-plane members, all started voting members.
ckx-node cka-c3-control-plane <<'NODE'
set -u
list=$(ETCDCTL_API=3 etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key --command-timeout=10s member list -w simple) \
  || { echo 'etcdctl member list failed' >&2; exit 1; }
[ "$(printf '%s\n' "$list" | grep -c .)" = 3 ] || { echo "expected 3 members, got: $list" >&2; exit 1; }
names=$(printf '%s\n' "$list" | awk -F', ' '$2 == "started" && $6 == "false" {print $3}' | sort | tr '\n' ' ')
[ "$names" = 'cka-c3-control-plane cka-c3-control-plane2 cka-c3-control-plane3 ' ] || { echo "members: $list" >&2; exit 1; }
exit 0
NODE
