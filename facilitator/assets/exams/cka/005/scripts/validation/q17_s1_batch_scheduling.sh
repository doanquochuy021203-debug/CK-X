#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
desired=$(kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
ready=$(kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{.status.readyReplicas}' 2>/dev/null) || exit 1
[ "$desired" = 2 ] && [ "$ready" = 2 ] || exit 1
nodes=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{range .items[*]}{.spec.nodeName}{"\n"}{end}' 2>/dev/null) || exit 1
[ "$(printf '%s\n' "$nodes" | grep -c .)" = 2 ] || exit 1
[ -z "$(printf '%s\n' "$nodes" | grep -v -x cka-c1-worker2 | grep .)" ]
