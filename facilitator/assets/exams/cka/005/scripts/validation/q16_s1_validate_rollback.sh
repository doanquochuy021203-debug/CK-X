#!/usr/bin/env bash
set -u
k() { kubectl --context cka-c1 -n rollout-lab "$@"; }
image=$(k get deployment api -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) || exit 1
strategy=$(k get deployment api -o jsonpath='{.spec.strategy.type}') || exit 1
surge=$(k get deployment api -o jsonpath='{.spec.strategy.rollingUpdate.maxSurge}') || exit 1
unavailable=$(k get deployment api -o jsonpath='{.spec.strategy.rollingUpdate.maxUnavailable}') || exit 1
current=$(k get deployment api -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}') || exit 1
ready=$(k get deployment api -o jsonpath='{.status.readyReplicas}') || exit 1
min=$(k get hpa api -o jsonpath='{.spec.minReplicas}' 2>/dev/null)
[ -n "$min" ] || min=2
# image=revision per ReplicaSet owned by api
rs=$(k get rs -l app=api -o jsonpath='{range .items[*]}{.spec.template.spec.containers[0].image}={.metadata.annotations.deployment\.kubernetes\.io/revision}{"\n"}{end}') || exit 1
revisions=$(printf '%s\n' "$rs" | grep -c '=[0-9]')
bad=$(printf '%s\n' "$rs" | awk -F= '$1 == "nginx:does-not-exist" {print $2}')
good=$(printf '%s\n' "$rs" | awk -F= '$1 == "nginx:1.27" {print $2}')
[ "$image" = "nginx:1.27" ] && [ "$strategy" = "RollingUpdate" ] && [ "$surge" = "1" ] && [ "$unavailable" = "0" ] || exit 1
[ "$revisions" -ge 3 ] && [ -n "$bad" ] && [ -n "$good" ] && [ "$good" = "$current" ] && [ "$current" -gt "$bad" ] || exit 1
[ -n "$ready" ] && [ "$ready" -ge "$min" ]
