#!/usr/bin/env bash
set -u
ctx=cka-c2
orig=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q5 -o jsonpath='{.data.kubeDnsUid}' 2>/dev/null)
[ -n "$orig" ] || { echo 'setup record kube-system/ckx-q5 is missing' >&2; exit 1; }
svc=$(kubectl --context "$ctx" -n kube-system get service kube-dns -o json 2>/dev/null) || { echo 'Service kube-dns not found' >&2; exit 1; }
uid=$(jq -r '.metadata.uid' <<<"$svc")
[ "$uid" = "$orig" ] || { echo 'Service kube-dns was deleted and recreated' >&2; exit 1; }
sel=$(jq -c '.spec.selector // {}' <<<"$svc")
[ "$sel" = '{"k8s-app":"kube-dns"}' ] || { echo "kube-dns selector is $sel" >&2; exit 1; }
# At least two ready endpoints (distinct addresses) that serve port 53.
count=0
for _ in $(seq 1 30); do
  count=$(kubectl --context "$ctx" -n kube-system get endpointslices -l kubernetes.io/service-name=kube-dns -o json 2>/dev/null \
    | jq -r '.items[] | select([.ports[]?.port] | index(53)) | .endpoints[]? | select(.conditions.ready == true) | .addresses[0]' 2>/dev/null \
    | sort -u | grep -c .)
  [ "$count" -ge 2 ] && exit 0
  sleep 2
done
echo "kube-dns has $count ready endpoints on port 53" >&2
exit 1
