#!/usr/bin/env bash
set -u
ns=untrusted-client
pod="ckx-v-12-$$-$RANDOM"
cleanup() { kubectl --context cka-c1 -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
kubectl --context cka-c1 -n "$ns" run "$pod" --image=busybox:1.36 --restart=Never --labels=role=frontend --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c1-worker"}}}' --command -- sh -c 'sleep 300' >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=120s >/dev/null 2>&1 || exit 1
if timeout 20 kubectl --context cka-c1 -n "$ns" exec "$pod" -- wget -T 5 -qO- http://db.np-db.svc.cluster.local/ >/dev/null 2>&1; then exit 1; fi
