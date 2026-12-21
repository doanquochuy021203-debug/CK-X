#!/usr/bin/env bash
set -u
dir=/home/candidate/exam/7
[ -s "$dir/members.txt" ] || { echo "$dir/members.txt is missing or empty" >&2; exit 1; }
[ -s "$dir/leader.txt" ] || { echo "$dir/leader.txt is missing or empty" >&2; exit 1; }
# Current members ("<id>,<name>") and the leader name, read on cka-c3-control-plane.
state() {
  ckx-node cka-c3-control-plane <<'NODE'
set -u
e() { ETCDCTL_API=3 etcdctl --endpoints=https://127.0.0.1:2379 --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt --key=/etc/kubernetes/pki/etcd/server.key --command-timeout=10s "$@"; }
list=$(e member list -w simple) || exit 1
printf '%s\n' "$list" | awk -F', ' 'NF {print "m=" $1 "," $3}'
# Find the "ID" and "IS LEADER" columns by header name (robust to extra columns).
e endpoint status --cluster -w table | awk -F'|' '
  /IS LEADER/ { for (i=1;i<=NF;i++) { h=$i; gsub(/^ +| +$/, "", h); if (h=="ID") ic=i; if (h=="IS LEADER") il=i }; next }
  ic && il { v=$il; gsub(/ /, "", v); if (v=="true") { id=$ic; gsub(/ /, "", id); print "l=" id } }'
NODE
}
norm_id() { local x; x=$(printf '%s' "$1" | tr 'A-F' 'a-f'); x=${x#0x}; while [ "${x#0}" != "$x" ] && [ -n "${x#0}" ]; do x=${x#0}; done; printf '%s' "$x"; }
# Normalise the candidate's members.txt: "<id>,<name>" or "<id> <name>", one per line.
file=$(tr -d '\r' < "$dir/members.txt" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | sed '/^$/d' | sed 's/[[:space:]]*,[[:space:]]*/,/; s/[[:space:]][[:space:]]*/,/')
[ "$(printf '%s\n' "$file" | grep -c .)" = 3 ] || { echo 'members.txt must contain exactly 3 lines' >&2; exit 1; }
filenorm=$(printf '%s\n' "$file" | while IFS=, read -r id name rest; do [ -z "$rest" ] || echo 'BAD'; echo "$(norm_id "$id"),$name"; done | sort)
leader_file=$(tr -d '[:space:]' < "$dir/leader.txt")
# Leadership can change during grading: retry a few times.
for _ in 1 2 3; do
  out=$(state) || { sleep 3; continue; }
  actual=$(printf '%s\n' "$out" | sed -n 's/^m=//p' | while IFS=, read -r id name; do echo "$(norm_id "$id"),$name"; done | sort)
  [ "$(printf '%s\n' "$actual" | grep -c .)" = 3 ] || { echo 'the etcd cluster does not have exactly 3 members' >&2; exit 1; }
  [ "$filenorm" = "$actual" ] || { echo "members.txt does not match the member list ($(printf '%s' "$actual" | tr '\n' ' '))" >&2; exit 1; }
  lid=$(norm_id "$(printf '%s\n' "$out" | sed -n 's/^l=//p' | head -n 1)")
  lname=$(printf '%s\n' "$actual" | awk -F, -v id="$lid" '$1 == id {print $2}')
  [ -n "$lname" ] && [ "$leader_file" = "$lname" ] && exit 0
  sleep 3
done
echo "leader.txt contains '$leader_file', current leader is '${lname:-unknown}'" >&2
exit 1
