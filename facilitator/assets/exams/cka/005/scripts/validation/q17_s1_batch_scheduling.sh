#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
desired=$(kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{.spec.replicas}' 2>/dev/null) || exit 1
ready=$(kubectl --context "$context" -n "$namespace" get deployment batch-job -o jsonpath='{.status.readyReplicas}' 2>/dev/null) || exit 1
[ "$desired" = 2 ] && [ "$ready" = 2 ] || exit 1
count=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{.items | length}' 2>/dev/null) || exit 1
[ "$count" = 2 ] || exit 1
node1=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{.items[0].spec.nodeName}' 2>/dev/null) || exit 1
node2=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{.items[1].spec.nodeName}' 2>/dev/null) || exit 1
[ "$node1" = cka-c1-worker2 ] && [ "$node2" = cka-c1-worker2 ]
