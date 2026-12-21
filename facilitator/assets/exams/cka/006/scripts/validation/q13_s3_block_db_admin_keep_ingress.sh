#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=secure-app
pod="ckx-v-13-$$-$RANDOM"
webpod="ckx-v-13w-$$-$RANDOM"
# Cheap checks first.
kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress >/dev/null 2>&1 || { echo 'NetworkPolicy secure-app/api-egress does not exist' >&2; exit 1; }
sel=$(kubectl --context "$ctx" -n "$ns" get networkpolicy api-egress -o jsonpath='{.spec.podSelector.matchLabels.app}' 2>/dev/null)
[ "$sel" = api ] || { echo "api-egress does not select app=api (matchLabels.app='$sel')" >&2; exit 1; }
pg_ip=$(kubectl --context "$ctx" -n db get service postgres -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
api_ip=$(kubectl --context "$ctx" -n "$ns" get service api -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
{ [ -n "$pg_ip" ] && [ -n "$api_ip" ]; } || { echo 'Service db/postgres or secure-app/api not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() {
  kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1
  kubectl --context "$ctx" -n web-ext delete pod "$webpod" --ignore-not-found=true --wait=false >/dev/null 2>&1
}
trap cleanup EXIT
ovr='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}'
kubectl --context "$ctx" -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --labels=app=api --overrides="$ovr" --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n web-ext run "$webpod" --image=busybox:1.36 --restart=Never --overrides="$ovr" --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n web-ext wait --for=condition=Ready pod/"$webpod" --timeout=120s >/dev/null 2>&1 || exit 1
# Positive control: db TCP 5432 reachable by IP (policy is not a deny-all, network works).
i=0; ok=0
while [ "$i" -lt 10 ]; do
  body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 5 -qO- "http://$pg_ip:5432/" 2>/dev/null) || body=
  if [ "$body" = pg ]; then ok=1; break; fi
  sleep 3
  i=$((i + 1))
done
[ "$ok" -eq 1 ] || { echo "positive control failed: app=api pod cannot reach postgres $pg_ip:5432" >&2; exit 1; }
# Negative: the same db pod on port 8080 must be blocked (two consecutive blocked attempts, bounded).
i=0; blocked=0
while [ "$i" -lt 10 ]; do
  if timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- wget -T 3 -qO- "http://$pg_ip:8080/" >/dev/null 2>&1; then
    blocked=0
  else
    blocked=$((blocked + 1))
    [ "$blocked" -ge 2 ] && break
  fi
  sleep 2
  i=$((i + 1))
done
[ "$blocked" -ge 2 ] || { echo "app=api pod can still reach postgres $pg_ip:8080" >&2; exit 1; }
# Ingress must be unaffected: a web-ext pod reaches the api Service on port 80.
i=0
while [ "$i" -lt 10 ]; do
  if timeout 15 kubectl --context "$ctx" -n web-ext exec "$webpod" -- wget -T 5 -qO- "http://$api_ip/" 2>/dev/null | grep -q 'Welcome to nginx'; then
    exit 0
  fi
  sleep 3
  i=$((i + 1))
done
echo "web-ext pod cannot reach api Service $api_ip:80 (ingress to app=api was affected)" >&2
exit 1
