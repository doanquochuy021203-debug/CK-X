#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=canary-lab
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
pod="ckx-v-11-$$-$RANDOM"
# Fail fast: routing cannot work until the HTTPRoute exists.
kubectl --context "$ctx" -n "$ns" get httproute shop-route >/dev/null 2>&1 || { echo 'HTTPRoute canary-lab/shop-route does not exist' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image="$img" --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sleep 300 >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
gw_addr() {
  local a
  a=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o jsonpath='{.status.addresses[0].value}' 2>/dev/null) || a=
  [ -n "$a" ] || a=$(kubectl --context "$ctx" -n envoy-gateway-system get service -l "gateway.envoyproxy.io/owning-gateway-name=shop-gw,gateway.envoyproxy.io/owning-gateway-namespace=$ns" -o jsonpath='{.items[0].spec.clusterIP}' 2>/dev/null) || a=
  printf '%s' "$a"
}
# Warm-up (bounded): wait until the route is programmed in Envoy and one canary request answers v2.
addr=; ok=0; i=0
while [ "$i" -lt 20 ]; do
  addr=$(gw_addr)
  if [ -n "$addr" ]; then
    body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -m 5 -H 'Host: shop.ckx.local' -H 'x-canary: true' "http://$addr/" 2>/dev/null) || body=
    if [ "$body" = v2 ]; then ok=1; break; fi
  fi
  sleep 3
  i=$((i + 1))
done
[ "$ok" -eq 1 ] || { echo "no canary request reached shop-v2 (gateway address: '$addr')" >&2; exit 1; }
# 10 requests with x-canary: true on one curl call (Envoy picks the route per request).
urls=()
for _ in 1 2 3 4 5 6 7 8 9 10; do urls+=("http://$addr/"); done
out=$(timeout 90 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -m 5 -w '\n' -H 'Host: shop.ckx.local' -H 'x-canary: true' "${urls[@]}" 2>/dev/null) || true
v2=$(printf '%s\n' "$out" | grep -cx 'v2')
if [ "$v2" -eq 10 ]; then exit 0; fi
echo "only $v2/10 requests with x-canary: true reached shop-v2" >&2
exit 1
