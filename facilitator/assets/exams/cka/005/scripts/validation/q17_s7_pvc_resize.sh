#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
actual=$(kubectl --context "$context" -n "$namespace" get pvc data-claim -o jsonpath='{.spec.resources.requests.storage}' 2>/dev/null) || exit 1
[ "$actual" = 2Gi ]
