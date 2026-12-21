#!/usr/bin/env bash
set -u
ctx=cka-c2
node=cka-c2-worker
ns=default
pod="ckx-v-1-$$-$RANDOM"
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
ready() { kubectl --context "$ctx" get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true; }
# Fail fast: the node must be Ready now, then stay Ready for 30 s.
[ "$(ready)" = True ] || { echo "$node is not Ready" >&2; exit 1; }
for _ in $(seq 1 6); do
  sleep 5
  [ "$(ready)" = True ] || { echo "$node lost Ready" >&2; exit 1; }
done
# A pod pinned to the worker must actually start there (proves kubelet can talk to containerd).
kubectl --context "$ctx" -n "$ns" run "$pod" --image=registry.k8s.io/pause:3.10 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c2-worker"}}}' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=90s >/dev/null 2>&1 || { echo "pod pinned to $node did not become Ready" >&2; exit 1; }
[ "$(kubectl --context "$ctx" -n "$ns" get pod "$pod" -o jsonpath='{.spec.nodeName}' 2>/dev/null)" = "$node" ]
