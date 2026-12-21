#!/usr/bin/env bash
set -u
# Q12 s2: the Corefile has a hosts block with "172.30.0.50 mirror.internal" and fallthrough, and
# mirror.internal resolves to 172.30.0.50.
ctx=cka-c1
ns=dns-rw
pod="ckx-v-12-$$-$RANDOM"
want=172.30.0.50
corefile=$(kubectl --context "$ctx" -n kube-system get configmap coredns -o jsonpath='{.data.Corefile}' 2>/dev/null) || corefile=
# Inside one hosts { ... } block: the entry and a fallthrough line.
printf '%s\n' "$corefile" | awk '
  /^[[:space:]]*hosts([[:space:]]|[{]|$)/ { inb = 1; ip = 0; ft = 0 }
  inb && /172\.30\.0\.50[[:space:]]+([^#]*[[:space:]])?mirror\.internal([[:space:]]|$)/ { ip = 1 }
  inb && /^[[:space:]]*fallthrough([[:space:]]|$)/ { ft = 1 }
  inb && /[}]/ { if (ip && ft) found = 1; inb = 0 }
  END { exit !found }' \
  || { echo 'Corefile has no hosts block with "172.30.0.50 mirror.internal" and fallthrough' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' \
  --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
out=
for _ in $(seq 1 30); do
  out=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- nslookup mirror.internal. 2>/dev/null) || true
  printf '%s\n' "$out" | sed -n 's/^Address[ 0-9]*:[[:space:]]*//p' | awk '{print $1}' | grep -qxF "$want" && exit 0
  sleep 3
done
echo "mirror.internal does not resolve to $want" >&2
printf '%s\n' "$out" >&2
exit 1
