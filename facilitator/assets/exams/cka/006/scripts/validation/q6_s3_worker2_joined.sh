#!/usr/bin/env bash
set -u
ctx=cka-c2
node=cka-c2-worker2
ns=default
pod="ckx-v-6-$$-$RANDOM"
cleanup() { kubectl --context "$ctx" -n "$ns" delete pod "$pod" --ignore-not-found=true --wait=false >/dev/null 2>&1; }
trap cleanup EXIT
# Fail fast: the node object must exist (it was deleted by setup), as a worker running kubelet v1.37.0.
info=$(kubectl --context "$ctx" get node "$node" -o json 2>/dev/null) || { echo "node $node is not registered" >&2; exit 1; }
[ "$(jq -r '.status.nodeInfo.kubeletVersion' <<<"$info")" = v1.37.0 ] || { echo 'kubelet version is not v1.37.0' >&2; exit 1; }
[ "$(jq -r '.metadata.labels | has("node-role.kubernetes.io/control-plane")' <<<"$info")" = false ] || { echo "$node joined as a control-plane node" >&2; exit 1; }
ready=
for _ in $(seq 1 30); do
  ready=$(kubectl --context "$ctx" get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
  [ "$ready" = True ] && break
  sleep 2
done
[ "$ready" = True ] || { echo "$node is not Ready" >&2; exit 1; }
kubectl --context "$ctx" -n "$ns" run "$pod" --image=registry.k8s.io/pause:3.10 --image-pull-policy=IfNotPresent --restart=Never \
  --overrides='{"apiVersion":"v1","spec":{"nodeSelector":{"kubernetes.io/hostname":"cka-c2-worker2"}}}' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" wait --for=condition=Ready pod/"$pod" --timeout=90s >/dev/null 2>&1 || { echo "pod pinned to $node did not become Ready" >&2; exit 1; }
[ "$(kubectl --context "$ctx" -n "$ns" get pod "$pod" -o jsonpath='{.spec.nodeName}' 2>/dev/null)" = "$node" ]
