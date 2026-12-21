#!/usr/bin/env bash
set -u
ctx=cka-c3
node=cka-c3-control-plane
api_up() { kubectl --context "$ctx" --request-timeout=5s get --raw /readyz >/dev/null 2>&1; }
# Only ckx-node touches the manifest, because the API may already be down when this script is re-run.
ckx-node "$node" <<'NODE' || exit 1
set -u
orig=/etc/kubernetes/.ckx-orig/kube-apiserver.yaml
man=/etc/kubernetes/manifests/kube-apiserver.yaml
mkdir -p /etc/kubernetes/.ckx-orig || exit 1
[ -f "$orig" ] || cp -p "$man" "$orig" || exit 1
grep -q -- '--etcd-servers=https://127.0.0.1:2379$' "$orig" || { echo "backup $orig has no --etcd-servers=https://127.0.0.1:2379" >&2; exit 1; }
cmp -s "$orig" "$man" || cp "$orig" "$man" || exit 1
NODE
# Bring the API back (needed after a previous run or a partial solve) so stale results can be removed.
up=0
for _ in $(seq 1 40); do
  if api_up; then up=1; break; fi
  sleep 3
done
if [ "$up" = 1 ]; then
  kubectl --context "$ctx" --request-timeout=10s -n default delete configmap api-restored --ignore-not-found=true >/dev/null 2>&1 || true
else
  echo 'warning: cka-c3 API did not come back before the fault was re-applied' >&2
fi
# Point the API server at the etcd peer port instead of the client port.
ckx-node "$node" <<'NODE' || exit 1
set -u
man=/etc/kubernetes/manifests/kube-apiserver.yaml
sed -i 's#--etcd-servers=https://127.0.0.1:2379$#--etcd-servers=https://127.0.0.1:2380#' "$man" || exit 1
grep -q -- '--etcd-servers=https://127.0.0.1:2380$' "$man" || exit 1
NODE
# Wait (bounded) until the API stops answering: two failed probes in a row.
fails=0
for _ in $(seq 1 40); do
  if api_up; then fails=0; else fails=$((fails + 1)); fi
  [ "$fails" -ge 2 ] && exit 0
  sleep 3
done
echo 'Timed out waiting for the cka-c3 API server to go down' >&2
exit 1
