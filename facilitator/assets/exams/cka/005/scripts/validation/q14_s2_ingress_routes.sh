#!/usr/bin/env bash
set -u
class=$(kubectl --context cka-c1 -n ing-lab get ingress store -o jsonpath='{.spec.ingressClassName}' 2>/dev/null) || exit 1
[ "$class" = nginx ] || exit 1
host=$(kubectl --context cka-c1 -n ing-lab get ingress store -o jsonpath='{.spec.rules[0].host}' 2>/dev/null) || exit 1
[ "$host" = store.ckx.local ] || exit 1
ns=ing-lab
pod="ckx-v-14-$$-$RANDOM"
trap 'kubectl --context cka-c1 -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1' EXIT
controller=$(kubectl --context cka-c1 -n ingress-nginx get service ingress-nginx-controller -o jsonpath='{.spec.clusterIP}' 2>/dev/null) || exit 1
[ -n "$controller" ] || exit 1
kubectl --context cka-c1 -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
i=0
while [ "$i" -lt 10 ]; do
  shop=$(timeout 15 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- --header='Host: store.ckx.local' "http://$controller/shop" 2>/dev/null) || shop=
  blog=$(timeout 15 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- --header='Host: store.ckx.local' "http://$controller/blog" 2>/dev/null) || blog=
  [ "$shop" = shop ] && [ "$blog" = blog ] && exit 0
  sleep 3
  i=$((i + 1))
done
exit 1
