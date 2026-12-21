#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=secure-app
pod="ckx-v-13-$$-$RANDOM"
# Cheap checks: the negative probe passes on an untouched cluster only if no policy is required, so require api-egress.
kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress >/dev/null 2>&1 || { echo 'NetworkPolicy secure-app/api-egress does not exist' >&2; exit 1; }
sel=$(kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress -o jsonpath='{.spec.podSelector.matchLabels.app}' 2>/dev/null)
[ "$sel" = api ] || { echo "api-egress does not select app=api (matchLabels.app='$sel')" >&2; exit 1; }
pg_ip=$(kubectl --context "$ctx" -n db get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
web_ip=$(kubectl --context "$ctx" -n web-ext get service web -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
{ [ -n "$pg_ip" ] && [ -n "$web_ip" ]; } || { echo 'Service db/postgres or web-ext/web not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --labels=app=api --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
# Positive control (by IP, independent of DNS): db TCP 5432 is reachable, so the policy is not a deny-all
# and the pod network works.
i=0; ok=0
while [ "$i" -lt 10 ]; do
  body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 5 -qO- "http://$pg_ip:5432/" 2>/dev/null) || body=
  if [ "$body" = pg ]; then ok=1; break; fi
  sleep 3
  i=$((i + 1))
done
[ "$ok" -eq 1 ] || { echo "positive control failed: app=api pod cannot reach postgres $pg_ip:5432" >&2; exit 1; }
# Negative: web-ext:80 must be blocked. Calico applies policy asynchronously, so require two consecutive
# blocked attempts within a bounded number of tries.
i=0; blocked=0
while [ "$i" -lt 10 ]; do
  if timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 3 -qO- "http://$web_ip/" >/dev/null 2>&1; then
    blocked=0
  else
    blocked=$((blocked + 1))
    [ "$blocked" -ge 2 ] && exit 0
  fi
  sleep 2
  i=$((i + 1))
done
echo "app=api pod can still reach web-ext web $web_ip:80" >&2
exit 1
