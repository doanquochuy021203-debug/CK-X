#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=canary-lab
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
pod="ckx-v-11-$$-$RANDOM"
kubectl --context "$ctx" -n "$ns" get httproute shop-route >/dev/null 2>&1 || { echo 'HTTPRoute canary-lab/shop-route does not exist' >&2; exit 1; }
# Cheap spec check: one rule without header matches sends weight 80 to shop-v1 and 20 to shop-v2 (port 80).
# One line per rule: "<H per header match>|<name>:<weight>:<port>,..."
rules=$(kubectl --context "$ctx" -n "$ns" get httproute shop-route -o jsonpath='{range .spec.rules[*]}{range .matches[*]}{range .headers[*]}H{end}{end}|{range .backendRefs[*]}{.name}:{.weight}:{.port},{end}{"\n"}{end}' 2>/dev/null) || rules=
spec_ok=0
while IFS= read -r r; do
  case "$r" in
    '|'*'shop-v1:80:80,'*)
      case "$r" in *'shop-v2:20:80,'*) spec_ok=1 ;; esac ;;
  esac
done <<< "$rules"
[ "$spec_ok" -eq 1 ] || { printf 'no rule without header match has backendRefs shop-v1 weight 80 and shop-v2 weight 20 (port 80):\n%s\n' "$rules" >&2; exit 1; }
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
# Warm-up (bounded): one request without the header must reach a backend.
addr=; ok=0; i=0
while [ "$i" -lt 20 ]; do
  addr=$(gw_addr)
  if [ -n "$addr" ]; then
    body=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -m 5 -H 'Host: shop.ckx.local' "http://$addr/" 2>/dev/null) || body=
    case "$body" in v1|v2) ok=1; break ;; esac
  fi
  sleep 3
  i=$((i + 1))
done
[ "$ok" -eq 1 ] || { echo "requests for shop.ckx.local do not reach shop-v1/shop-v2 (gateway address: '$addr')" >&2; exit 1; }
# 40 requests without the header in one curl call (Envoy picks the weighted backend per request).
# Expected about 32 v1 / 8 v2; accept v1 in 24..39 and v2 >= 1.
urls=()
i=0
while [ "$i" -lt 40 ]; do urls+=("http://$addr/"); i=$((i + 1)); done
out=$(timeout 120 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -m 5 -w '\n' -H 'Host: shop.ckx.local' "${urls[@]}" 2>/dev/null) || true
v1=$(printf '%s\n' "$out" | grep -cx 'v1')
v2=$(printf '%s\n' "$out" | grep -cx 'v2')
if [ "$v1" -lt 24 ] || [ "$v1" -gt 39 ] || [ "$v2" -lt 1 ]; then
  echo "weighted split out of tolerance: v1=$v1 v2=$v2 of 40" >&2
  exit 1
fi
# The route must be limited to hostname shop.ckx.local: another host gets 404 from the Gateway.
code=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -o /dev/null -m 5 -w '%{http_code}' -H 'Host: other.ckx.local' "http://$addr/" 2>/dev/null) || code=
[ "$code" = 404 ] || { echo "request for other.ckx.local returned HTTP '$code', expected 404" >&2; exit 1; }
exit 0
