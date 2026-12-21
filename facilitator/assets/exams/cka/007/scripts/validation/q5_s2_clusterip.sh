#!/usr/bin/env bash
set -u
ctx=cka-c3
ns=svc-lab
node=cka-c3-control-plane
img='curlimages/curl:8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c'
pod="ckx-v-5-$$-$RANDOM"
k() { kubectl --context "$ctx" --request-timeout=15s "$@"; }
# Fail fast: without a Ready kube-proxy on the probe node no new Service rule can exist.
kp=$(k -n kube-system get pods -l k8s-app=kube-proxy --field-selector "spec.nodeName=$node" -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null)
printf '%s\n' "$kp" | grep -qx True || { echo "kube-proxy is not Ready on $node" >&2; exit 1; }
ip=$(k -n "$ns" get service orders -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[[ $ip =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo 'Service svc-lab/orders has no ClusterIP' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c3-control-plane"},"tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}'
kubectl --context "$ctx" -n "$ns" run "$pod" --image="$img" --image-pull-policy=IfNotPresent --restart=Never --labels=ckx-probe=q5 \
  --overrides="$overrides" --command -- sleep 300 >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=90s >/dev/null 2>&1 || { echo 'probe pod did not become Ready' >&2; exit 1; }
code=
for _ in $(seq 1 10); do
  code=$(timeout 15 kubectl --context "$ctx" -n "$ns" exec "$pod" -- curl -s -o /dev/null -m 4 -w '%{http_code}' "http://$ip/" 2>/dev/null) || code=
  [ "$code" = 200 ] && exit 0
  sleep 3
done
echo "http://$ip/ (ClusterIP of orders) returned '$code' from a pod on $node, expected 200" >&2
exit 1
