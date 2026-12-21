#!/usr/bin/env bash
set -u
# Q11 s3: api-egress exists; an app=api pod reaches postgres 5432 by name (DNS works) and cannot reach frontend.
ctx=cka-c1
ns=payments
pod="ckx-v-11e-$$-$RANDOM"
kubectl --context "$ctx" -n "$ns" get networkpolicy default-deny >/dev/null 2>&1 || { echo 'NetworkPolicy payments/default-deny does not exist' >&2; exit 1; }
ae=$(kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress -o json 2>/dev/null) || { echo 'NetworkPolicy payments/api-egress does not exist' >&2; exit 1; }
printf '%s' "$ae" | jq -e '.spec.podSelector.matchLabels.app == "api" and any(.spec.policyTypes[]?; . == "Egress")' >/dev/null 2>&1 \
  || { echo 'api-egress must select app=api and have policyType Egress' >&2; exit 1; }
pg_ip=$(kubectl --context "$ctx" -n db get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
web_ip=$(kubectl --context "$ctx" -n frontend get service web -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
{ [ -n "$pg_ip" ] && [ -n "$web_ip" ]; } || { echo 'Service db/postgres or frontend/web not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
# The probe pod has only app=api: Service payments/api also selects component=server, so it is no endpoint.
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --labels=app=api --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
# Positive: DNS resolves postgres.db to its ClusterIP and TCP 5432 by name answers "pg" (bounded retries).
i=0; ok=0; dns=; body=
while [ "$i" -lt 15 ]; do
  dns=$(timeout 20 kubectl --context "$ctx" -n "$ns" exec "$pod" -- nslookup postgres.db.svc.cluster.local. 2>/dev/null) || true
  body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 5 -qO- http://postgres.db.svc.cluster.local:5432/ 2>/dev/null) || body=
  # "Address: <ip>" (new busybox) or "Address 1: <ip> <name>" (old); the server line ends with ":53" and never matches.
  if printf '%s\n' "$dns" | sed -n 's/^Address[ 0-9]*:[[:space:]]*//p' | awk '{print $1}' | grep -qxF "$pg_ip" && [ "$body" = pg ]; then
    ok=1; break
  fi
  sleep 3
  i=$((i + 1))
done
if [ "$ok" -ne 1 ]; then
  echo "app=api pod: DNS for postgres.db (want $pg_ip) or TCP 5432 by name (body='$body', want pg) failed" >&2
  printf '%s\n' "$dns" >&2
  exit 1
fi
# Negative: frontend web (by IP, port 80) must be blocked: two consecutive blocked attempts, bounded.
i=0; n=0
while [ "$i" -lt 10 ]; do
  if timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 3 -qO- "http://$web_ip/" >/dev/null 2>&1; then
    n=0
  else
    n=$((n + 1))
    [ "$n" -ge 2 ] && exit 0
  fi
  sleep 2
  i=$((i + 1))
done
echo "app=api pod can still reach frontend web $web_ip:80" >&2
exit 1
