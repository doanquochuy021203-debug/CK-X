#!/usr/bin/env bash
set -u
ctx=cka-c2
read -r spec ready < <(kubectl --context "$ctx" -n kube-system get deployment coredns -o jsonpath='{.spec.replicas} {.status.readyReplicas}{"\n"}' 2>/dev/null)
spec=${spec:-0}
[ "$spec" -ge 2 ] 2>/dev/null || { echo "coredns spec.replicas is $spec" >&2; exit 1; }
for _ in $(seq 1 30); do
  ready=$(kubectl --context "$ctx" -n kube-system get deployment coredns -o jsonpath='{.status.readyReplicas}' 2>/dev/null)
  [ "${ready:-0}" -ge 2 ] 2>/dev/null && exit 0
  sleep 2
done
echo "coredns readyReplicas is ${ready:-0}" >&2
exit 1
