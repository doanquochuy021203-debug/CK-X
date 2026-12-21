#!/usr/bin/env bash
set -u
node=cka-c3-control-plane2
dir=/home/candidate/exam/2
mkdir -p "$dir" || exit 1
rm -f "$dir/endpoint.txt"
# Back up the manifest once, restore it, then make it unparsable (a TAB before "containers:") and restart the kubelet:
# the kubelet keeps a running static pod until it restarts, so the restart is what stops kube-apiserver on this node.
ckx-node "$node" <<'NODE' || exit 1
set -u
orig=/etc/kubernetes/.ckx-orig/kube-apiserver.yaml
man=/etc/kubernetes/manifests/kube-apiserver.yaml
mkdir -p /etc/kubernetes/.ckx-orig || exit 1
[ -f "$orig" ] || cp -p "$man" "$orig" || exit 1
grep -q '^  containers:$' "$orig" || { echo "backup $orig has no '  containers:' line" >&2; exit 1; }
cmp -s "$orig" "$man" || cp "$orig" "$man" || exit 1
sed -i 's/^  containers:$/\tcontainers:/' "$man" || exit 1
grep -q "$(printf '^\tcontainers:$')" "$man" || { echo 'fault was not applied' >&2; exit 1; }
systemctl restart kubelet || exit 1
# Wait (bounded) until no kube-apiserver container runs and the local endpoint stops answering.
for _ in $(seq 1 40); do
  sleep 3
  [ -n "$(crictl ps --name kube-apiserver --state running -q 2>/dev/null)" ] && continue
  [ "$(curl -sk -m 3 https://127.0.0.1:6443/readyz 2>/dev/null)" = ok ] && continue
  exit 0
done
echo 'kube-apiserver on cka-c3-control-plane2 did not stop' >&2
exit 1
NODE
exit 0
