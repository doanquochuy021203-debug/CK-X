#!/usr/bin/env bash
set -u
context=cka-c1
namespace=stateful-lab
kubectl --context "$context" -n "$namespace" get configmap app-config -o jsonpath='{.data.APP_MODE}' 2>/dev/null | grep -qx 'batch' || exit 1
pod=$(kubectl --context "$context" -n "$namespace" get pods -l app=batch-job -o jsonpath='{.items[0].metadata.name}' 2>/dev/null) || exit 1
[ -n "$pod" ] || exit 1
value=$(kubectl --context "$context" -n "$namespace" exec "$pod" -- printenv APP_MODE 2>/dev/null) || exit 1
[ "$value" = batch ]
