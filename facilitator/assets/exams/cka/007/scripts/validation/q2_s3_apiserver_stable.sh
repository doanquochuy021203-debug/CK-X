#!/usr/bin/env bash
# shellcheck disable=SC2015 # "A && B || { fail; }" is the intended guard pattern
set -u
ctx=cka-c3
node=cka-c3-control-plane2
mirror=kube-apiserver-cka-c3-control-plane2
# Cheap checks first: manifest fixed, container running, main flags identical to the original manifest.
ckx-node "$node" <<'NODE' || exit 1
set -u
orig=/etc/kubernetes/.ckx-orig/kube-apiserver.yaml
man=/etc/kubernetes/manifests/kube-apiserver.yaml
[ -f "$orig" ] && [ -f "$man" ] || { echo 'manifest or its backup is missing' >&2; exit 1; }
if grep -q "$(printf '\t')" "$man"; then echo "$man still contains TAB characters" >&2; exit 1; fi
for f in advertise-address etcd-servers service-cluster-ip-range tls-cert-file client-ca-file secure-port; do
  a=$(grep -o -- "--$f=[^ \"']*" "$orig" | sort -u)
  b=$(grep -o -- "--$f=[^ \"']*" "$man" | sort -u)
  [ -n "$a" ] && [ "$a" = "$b" ] || { echo "flag --$f differs from the original: '$b' (expected '$a')" >&2; exit 1; }
done
[ -n "$(crictl ps --name kube-apiserver --state running -q 2>/dev/null)" ] || { echo 'no running kube-apiserver container' >&2; exit 1; }
exit 0
NODE
# Behaviour: local /readyz is ok, the node is Ready, and the mirror pod is Ready with the container that really runs on
# the node, unchanged for 30 s. After a repair the kubelet may replace the container once, so a change only resets
# the 30 s window (overall limit about 120 s).
state() {
  local readyz cid nready mready mcid
  readyz=$(ckx-node "$node" 'curl -sk -m 4 https://127.0.0.1:6443/readyz; echo; crictl ps --name kube-apiserver --state running -q 2>/dev/null | head -n 1' 2>/dev/null | tr -d '\r')
  cid=$(printf '%s\n' "$readyz" | sed -n 2p)
  readyz=$(printf '%s\n' "$readyz" | sed -n 1p)
  nready=$(kubectl --context "$ctx" --request-timeout=5s get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
  mready=$(kubectl --context "$ctx" --request-timeout=5s -n kube-system get pod "$mirror" -o jsonpath='{.status.containerStatuses[0].ready}' 2>/dev/null)
  mcid=$(kubectl --context "$ctx" --request-timeout=5s -n kube-system get pod "$mirror" -o jsonpath='{.status.containerStatuses[0].containerID}' 2>/dev/null)
  [ "$readyz" = ok ] && [ "$nready" = True ] && [ "$mready" = true ] && [ -n "$cid" ] || { echo bad; return; }
  case "$mcid" in
    *"$cid"*) echo "ok $mcid" ;;
    *) echo bad ;;
  esac
}
first='' stable=0 cur=''
for _ in $(seq 1 20); do
  cur=$(state)
  case "$cur" in
    ok\ *) if [ "$cur" = "$first" ]; then stable=$((stable + 5)); else first=$cur stable=0; fi ;;
    *) first='' stable=0 ;;
  esac
  [ "$stable" -ge 30 ] && exit 0
  sleep 5
done
echo "kube-apiserver on $node was not ready/stable for 30 s (readyz, node Ready, mirror pod Ready with the running container)" >&2
exit 1
