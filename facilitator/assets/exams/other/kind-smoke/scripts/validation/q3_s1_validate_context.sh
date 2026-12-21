#!/usr/bin/env bash
set -u
kubectl --context cka-c2 -n context-check get configmap location >/dev/null 2>&1 || exit 1
if kubectl --context cka-c1 -n context-check get configmap location >/dev/null 2>&1; then
  exit 1
fi
value=$(kubectl --context cka-c2 -n context-check get configmap location -o jsonpath='{.data.cluster}' 2>/dev/null) || exit 1
[ "$value" = "cka-c2" ]
