#!/usr/bin/env bash
set -u
# Q12 s1: the Corefile uses the rewrite plugin for db.prod.internal, and db.prod.internal resolves to the
# ClusterIP of Service dns-rw/postgres.
ctx=cka-c1
ns=dns-rw
pod="ckx-v-12-$$-$RANDOM"
corefile=$(kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' 2>/dev/null) || corefile=
grep -Eq '(^|[[:space:]])rewrite([[:space:]]|$)' <<<"$corefile" || { echo 'Corefile does not use the rewrite plugin' >&2; exit 1; }
grep -q 'db\.prod\.internal' <<<"$corefile" || { echo 'Corefile does not mention db.prod.internal' >&2; exit 1; }
pg_ip=$(kubectl --context "$ctx" -n "$ns" get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[ -n "$pg_ip" ] || { echo 'Service dns-rw/postgres not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' \
  --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
# The reload plugin applies a ConfigMap change only after the kubelet synced the volume (up to ~90 s): retry, bounded.
out=
for _ in $(seq 1 30); do
  out=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- nslookup db.prod.internal. 2>/dev/null) || true
  # "Address: <ip>" (new busybox) or "Address 1: <ip> <name>" (old); the server line ends with ":53" and never matches.
  printf '%s\n' "$out" | sed -n 's/^Address[ 0-9]*:[[:space:]]*//p' | awk '{print $1}' | grep -qxF "$pg_ip" && exit 0
  sleep 3
done
echo "db.prod.internal does not resolve to $pg_ip (ClusterIP of dns-rw/postgres)" >&2
printf '%s\n' "$out" >&2
exit 1
