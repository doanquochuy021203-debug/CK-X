#!/usr/bin/env bash
set -u
ns=gw-lab
pod="ckx-v-13-$$-$RANDOM"
# Fail fast: routing cannot work until both the Gateway and the HTTPRoute exist.
kubectl --context cka-c1 -n "$ns" get gateway main-gw >/dev/null 2>&1 || { echo 'Gateway gw-lab/main-gw does not exist' >&2; exit 1; }
kubectl --context cka-c1 -n "$ns" get httproute app-route >/dev/null 2>&1 || { echo 'HTTPRoute gw-lab/app-route does not exist' >&2; exit 1; }
trap 'kubectl --context cka-c1 -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1' EXIT
kubectl --context cka-c1 -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
i=0
while [ "$i" -lt 20 ]; do
  address=$(kubectl --context cka-c1 -n "$ns" get gateway main-gw -o jsonpath='{.status.addresses[0].value}' 2>/dev/null) || address=
  [ -n "$address" ] || address=$(kubectl --context cka-c1 -n envoy-gateway-system get service -l gateway.envoyproxy.io/owning-gateway-name=main-gw -o jsonpath='{.items[0].spec.clusterIP}' 2>/dev/null) || address=
  if [ -n "$address" ]; then
    v1=$(timeout 10 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- "http://$address/v1" 2>/dev/null) || v1=
    v2=$(timeout 10 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- "http://$address/v2" 2>/dev/null) || v2=
    [ "$v1" = v1 ] && [ "$v2" = v2 ] && exit 0
  fi
  sleep 3
  i=$((i + 1))
done
exit 1
