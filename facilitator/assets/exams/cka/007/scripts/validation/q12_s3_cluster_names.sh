#!/usr/bin/env bash
set -u
# Q12 s3: the Corefile was changed for this task (paired positive check) and cluster Service names still
# resolve: kubernetes.default and postgres.dns-rw.
ctx=cka-c1
ns=dns-rw
pod="ckx-v-12-$$-$RANDOM"
corefile=$(kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' 2>/dev/null) || corefile=
orig=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q12-corefile -o jsonpath='{.data.Corefile}' 2>/dev/null) || orig=
[ -n "$corefile" ] || { echo 'cannot read the CoreDNS Corefile' >&2; exit 1; }
[ "$corefile" != "$orig" ] || { echo 'Corefile is unchanged' >&2; exit 1; }
grep -Eq 'db\.prod\.internal|mirror\.internal' <<<"$corefile" || { echo 'Corefile has no entry for db.prod.internal or mirror.internal' >&2; exit 1; }
k_ip=$(kubectl --context "$ctx" -n default get service kubernetes -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
pg_ip=$(kubectl --context "$ctx" -n "$ns" get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
{ [ -n "$k_ip" ] && [ -n "$pg_ip" ]; } || { echo 'cannot read ClusterIPs of default/kubernetes and dns-rw/postgres' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' \
  --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
resolves() {  # $1 name, $2 expected IP
  timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- nslookup "$1" 2>/dev/null \
    | sed -n 's/^Address[ 0-9]*:[[:space:]]*//p' | awk '{print $1}' | grep -qxF "$2"
}
for _ in $(seq 1 20); do
  resolves kubernetes.default.svc.cluster.local. "$k_ip" && resolves postgres.dns-rw.svc.cluster.local. "$pg_ip" && exit 0
  sleep 3
done
echo "cluster names do not resolve: kubernetes.default (want $k_ip) / postgres.dns-rw (want $pg_ip)" >&2
exit 1
