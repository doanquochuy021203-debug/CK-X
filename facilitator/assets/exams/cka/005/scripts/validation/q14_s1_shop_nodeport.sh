#!/usr/bin/env bash
set -u
type=$(kubectl --context cka-c1 -n ing-lab get service shop -o jsonpath='{.spec.type}' 2>/dev/null) || exit 1
port=$(kubectl --context cka-c1 -n ing-lab get service shop -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null) || exit 1
[ "$type" = NodePort ] && [ "$port" = 30080 ] || exit 1
ns=ing-lab
pod="ckx-v-14-$$-$RANDOM"
cleanup() { kubectl --context cka-c1 -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
nodeip=$(kubectl --context cka-c1 get node cka-c1-worker -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null) || exit 1
[ -n "$nodeip" ] || exit 1
kubectl --context cka-c1 -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
body=$(timeout 20 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- "http://$nodeip:30080/" 2>/dev/null) || exit 1
[ "$body" = shop ]
