#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=lb-lab
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
pod="ckx-v-12-$$-$RANDOM"
lbfile=/home/candidate/exam/12/lb-ip.txt
# Cheap checks first.
kubectl --context "$ctx" -n "$ns" get service storefront-lb >/dev/null 2>&1 || { echo 'Service lb-lab/storefront-lb does not exist' >&2; exit 1; }
type=$(kubectl --context "$ctx" -n "$ns" get service storefront-lb -o jsonpath='{.spec.type}' 2>/dev/null)
[ "$type" = LoadBalancer ] || { echo "Service storefront-lb has type '$type'" >&2; exit 1; }
ports=$(kubectl --context "$ctx" -n "$ns" get service storefront-lb -o jsonpath='{range .spec.ports[*]}{.port}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$ports" | grep -qx 80 || { echo 'Service storefront-lb does not expose port 80' >&2; exit 1; }
[ -s "$lbfile" ] || { echo "$lbfile is missing or empty" >&2; exit 1; }
file_ip=$(tr -d '[:space:]' < "$lbfile")
# Bounded wait for MetalLB to assign the external IP.
lb_ip=; i=0
while [ "$i" -lt 30 ]; do
  lb_ip=$(kubectl --context "$ctx" -n "$ns" get service storefront-lb -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null) || lb_ip=
  [ -n "$lb_ip" ] && break
  sleep 2
  i=$((i + 1))
done
[ -n "$lb_ip" ] || { echo 'Service storefront-lb has no external IP' >&2; exit 1; }
[ "$file_ip" = "$lb_ip" ] || { echo "lb-ip.txt contains '$file_ip', Service external IP is '$lb_ip'" >&2; exit 1; }
# Behaviour: HTTP 200 on the external IP from a pod (the jumphost cannot reach MetalLB addresses).
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n "$ns" run "$pod" --image="$img" --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sleep 300 >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
i=0; code=
while [ "$i" -lt 10 ]; do
  code=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -o /dev/null -m 5 -w '%{http_code}' "http://$lb_ip/" 2>/dev/null) || code=
  [ "$code" = 200 ] && exit 0
  sleep 3
  i=$((i + 1))
done
echo "http://$lb_ip/ returned HTTP '$code', expected 200" >&2
exit 1
