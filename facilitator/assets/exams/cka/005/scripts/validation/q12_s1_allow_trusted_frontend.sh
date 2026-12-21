#!/usr/bin/env bash
set -u
ns=trusted-client
pod="ckx-v-12-$$-$RANDOM"
cleanup() { kubectl --context cka-c1 -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
# Default-allow also lets this connection through, so first require a NetworkPolicy that selects the db pods.
kubectl --context cka-c1 -n np-db get networkpolicy -o jsonpath='{range .items[*]}{.spec.podSelector.matchLabels.app}{"\n"}{end}' 2>/dev/null | grep -qx db || { echo 'no NetworkPolicy in np-db selects app=db' >&2; exit 1; }
kubectl --context cka-c1 -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --labels=role=frontend --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
timeout 20 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- http://db.np-db.svc.cluster.local/ >/dev/null 2>&1
