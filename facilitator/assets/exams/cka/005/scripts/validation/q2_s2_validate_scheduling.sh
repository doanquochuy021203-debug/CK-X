#!/usr/bin/env bash
set -u
ns=scheduling-repair
scheduled=$(kubectl --context cka-c2 -n "$ns" get pod unscheduled -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
[ -n "$scheduled" ] || exit 1
probe=ckx-v-2-$$-$RANDOM
trap 'kubectl --context cka-c2 -n "$ns" delete pod "$probe" --ignore-not-found --wait=false >/dev/null 2>&1 || true' EXIT
kubectl --context cka-c2 -n "$ns" run "$probe" --image=registry.k8s.io/pause:3.10 --restart=Never --overrides='{"spec":{"tolerations":[{"key":"node-role.kubernetes.io/control-plane","operator":"Exists","effect":"NoSchedule"}]}}' >/dev/null || exit 1
for _ in $(seq 1 60); do
  assigned=$(kubectl --context cka-c2 -n "$ns" get pod "$probe" -o jsonpath='{.spec.nodeName}' 2>/dev/null || true)
  if [ -n "$assigned" ]; then exit 0; fi
  sleep 2
done
echo 'scheduler did not assign the temporary pod' >&2
exit 1
