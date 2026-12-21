#!/usr/bin/env bash
set -u
# Q11 s1: policies default-deny and api-ingress exist, and a role=web pod in frontend reaches api on 8080 and 8085.
ctx=cka-c1
pod="ckx-v-11-$$-$RANDOM"
# Cheap checks: without policies everything is allowed, so the positive probes alone would pass untouched.
for p in default-deny api-ingress; do
  kubectl --context "$ctx" -n payments get networkpolicy "$p" >/dev/null 2>&1 || { echo "NetworkPolicy payments/$p does not exist" >&2; exit 1; }
done
api_ip=$(kubectl --context "$ctx" -n payments get service api -o jsonpath='{.spec.clusterIP}' 2>/dev/null)
[ -n "$api_ip" ] || { echo 'Service payments/api not found (re-run the question setup)' >&2; exit 1; }
# shellcheck disable=SC2317 # called from trap
cleanup() { kubectl --context "$ctx" -n frontend delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context "$ctx" -n frontend run "$pod" --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --labels=role=web --command -- sh -c 'sleep 600' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n frontend wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
# Calico programs policies for a new endpoint asynchronously: retry (bounded).
i=0; b1=; b2=
while [ "$i" -lt 15 ]; do
  b1=$(timeout 15 kubectl --context "$ctx" -n frontend exec "$pod" -- wget -T 4 -qO- "http://$api_ip:8080/" 2>/dev/null) || b1=
  b2=$(timeout 15 kubectl --context "$ctx" -n frontend exec "$pod" -- wget -T 4 -qO- "http://$api_ip:8085/" 2>/dev/null) || b2=
  [ "$b1" = api-8080 ] && [ "$b2" = api-8085 ] && exit 0
  sleep 3
  i=$((i + 1))
done
echo "role=web pod in frontend -> api $api_ip: 8080 body='$b1' (want api-8080), 8085 body='$b2' (want api-8085)" >&2
exit 1
