#!/usr/bin/env bash
set -u
image=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null) || exit 1
ready=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.status.readyReplicas}' 2>/dev/null) || exit 1
desired=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
strategy=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.spec.strategy.type}') || exit 1
surge=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.spec.strategy.rollingUpdate.maxSurge}') || exit 1
unavailable=$(kubectl --context cka-c1 -n rollout-lab get deployment api -o jsonpath='{.spec.strategy.rollingUpdate.maxUnavailable}') || exit 1
history=$(kubectl --context cka-c1 -n rollout-lab rollout history deployment/api 2>/dev/null) || exit 1
revisions=$(printf '%s\n' "$history" | awk 'NR > 1 && $1 ~ /^[0-9]+$/ {count++} END {print count+0}')
[ "$image" = "nginx:1.27" ] && [ "$ready" = "$desired" ] && [ "$desired" = "4" ] && [ "$strategy" = "RollingUpdate" ] && [ "$surge" = "1" ] && [ "$unavailable" = "0" ] && [ "$revisions" -ge 3 ]
