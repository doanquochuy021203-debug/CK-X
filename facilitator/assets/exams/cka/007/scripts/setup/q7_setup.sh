#!/usr/bin/env bash
set -u
dir=/home/candidate/exam/7
mkdir -p "$dir" || exit 1
rm -f "$dir/members.txt" "$dir/leader.txt"
# From cka-c3-control-plane: remove any stray member left by a previous run, then add a learner whose peer does not exist.
# It stays "unstarted" with an empty name; quorum and the other members are not affected.
ckx-node cka-c3-control-plane <<'NODE' || exit 1
set -u
e() { ETCDCTL_API=3 etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key --command-timeout=10s "$@"; }
list=$(e member list -w simple) || { echo 'etcdctl member list failed' >&2; exit 1; }
printf '%s\n' "$list" | awk -F', ' '$2 == "unstarted" || $4 ~ /172\.31\.255\.254/ {print $1}' | while read -r id; do
  e member remove "$id" >/dev/null || exit 1
done
e member add ckx-stale --learner --peer-urls=https://172.31.255.254:2380 >/dev/null || { echo 'member add failed' >&2; exit 1; }
list=$(e member list -w simple) || exit 1
[ "$(printf '%s\n' "$list" | grep -c .)" = 4 ] || { echo "unexpected member list: $list" >&2; exit 1; }
[ "$(printf '%s\n' "$list" | awk -F', ' '$2 == "unstarted"' | grep -c .)" = 1 ] || exit 1
exit 0
NODE
exit 0
