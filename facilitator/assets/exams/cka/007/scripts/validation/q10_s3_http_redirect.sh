#!/usr/bin/env bash
set -u
# Plain HTTP to Gateway shop-gw for shop.ckx.local answers 301 with Location https://shop.ckx.local/ (path kept for /api).
ctx=cka-c1
ns=web-migrate
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
pod="ckx-v-10-$$-$RANDOM"
kubectl --context "$ctx" -n "$ns" get gateway shop-gw >/dev/null 2>&1 || { echo 'Gateway web-migrate/shop-gw does not exist' >&2; exit 1; }
[ -n "$(kubectl --context "$ctx" -n "$ns" get httproute -o name 2>/dev/null)" ] || { echo 'no HTTPRoute in web-migrate' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image="$img" --restart=Never --command -- sleep 300 >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
gw_addr() {
  local a
  a=$(kubectl --context "$ctx" -n "$ns" get gateway shop-gw -o jsonpath='{.status.addresses[0].value}' 2>/dev/null) || a=
  [ -n "$a" ] || a=$(kubectl --context "$ctx" -n envoy-gateway-system get service -l "gateway.envoyproxy.io/owning-gateway-name=shop-gw,gateway.envoyproxy.io/owning-gateway-namespace=$ns" -o jsonpath='{.items[0].spec.clusterIP}' 2>/dev/null) || a=
  printf '%s' "$a"
}
# Prints "<code>|<Location header>" without following the redirect.
probe() {
  timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -o /dev/null -m 5 -w '%{http_code}|%header{location}' \
    -H 'Host: shop.ckx.local' "http://$1$2" 2>/dev/null
}
addr=; root=; api=; i=0
while [ "$i" -lt 20 ]; do
  addr=$(gw_addr)
  if [ -n "$addr" ]; then
    root=$(probe "$addr" /) || root=
    api=$(probe "$addr" /api) || api=
    if [ "$root" = '301|https://shop.ckx.local/' ] && [ "$api" = '301|https://shop.ckx.local/api' ]; then exit 0; fi
  fi
  sleep 3
  i=$((i + 1))
done
echo "HTTP via gateway '$addr': / -> '$root', /api -> '$api' (want 301|https://shop.ckx.local/ and 301|https://shop.ckx.local/api)" >&2
exit 1
