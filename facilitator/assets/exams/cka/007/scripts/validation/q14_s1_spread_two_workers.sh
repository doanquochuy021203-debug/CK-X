#!/usr/bin/env bash
set -u
# Q14 s1: Deployment edge has 4 Ready Pods in its newest ReplicaSet, exactly 2 on cka-c1-worker and 2 on
# cka-c1-worker2, and no Pod of app=edge on cka-c1-control-plane.
k() { kubectl --context cka-c1 -n edge-lab "$@"; }
k get deployment edge >/dev/null 2>&1 || { echo 'Deployment edge not found' >&2; exit 1; }
[ "$(k get deployment edge -o jsonpath='{.spec.replicas}')" = 4 ] || { echo 'spec.replicas is not 4' >&2; exit 1; }

end=$((SECONDS + 120))
msg=''
while :; do
  s=$(k get deployment edge -o jsonpath='{.metadata.generation}|{.status.observedGeneration}|{.status.replicas}|{.status.updatedReplicas}|{.status.readyReplicas}|{.metadata.annotations.deployment\.kubernetes\.io/revision}' 2>/dev/null)
  IFS='|' read -r gen obs rep upd rdy rev <<<"$s"
  if [ -n "$gen" ] && [ "$gen" = "$obs" ] && [ "$rep" = 4 ] && [ "$upd" = 4 ] && [ "$rdy" = 4 ]; then
    hash=$(k get rs -l app=edge -o jsonpath='{range .items[*]}{.metadata.annotations.deployment\.kubernetes\.io/revision}={.metadata.labels.pod-template-hash}{"\n"}{end}' | awk -F= -v r="$rev" '$1 == r {print $2; exit}')
    pods=$(k get pods -l app=edge -o jsonpath='{range .items[*]}{.metadata.labels.pod-template-hash}|{.metadata.deletionTimestamp}|{.status.conditions[?(@.type=="Ready")].status}|{.spec.nodeName}{"\n"}{end}' 2>/dev/null)
    cp=$(printf '%s\n' "$pods" | awk -F'|' '$4 == "cka-c1-control-plane"' | grep -c .)
    w1=$(printf '%s\n' "$pods" | awk -F'|' -v h="$hash" '$1 == h && $2 == "" && $3 == "True" && $4 == "cka-c1-worker"' | grep -c .)
    w2=$(printf '%s\n' "$pods" | awk -F'|' -v h="$hash" '$1 == h && $2 == "" && $3 == "True" && $4 == "cka-c1-worker2"' | grep -c .)
    total=$(printf '%s\n' "$pods" | awk -F'|' -v h="$hash" '$1 == h && $2 == "" && $3 == "True"' | grep -c .)
    [ -n "$hash" ] && [ "$cp" = 0 ] && [ "$w1" = 2 ] && [ "$w2" = 2 ] && [ "$total" = 4 ] && exit 0
    msg="newest ReplicaSet Ready Pods: total=$total cka-c1-worker=$w1 cka-c1-worker2=$w2; Pods on control plane=$cp"
  else
    msg="rollout not complete: $s"
  fi
  [ "$SECONDS" -lt "$end" ] || { echo "$msg" >&2; exit 1; }
  sleep 3
done
