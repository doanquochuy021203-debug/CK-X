#!/usr/bin/env bash
set -u
value=$(kubectl --context cka-c3 --request-timeout=5s -n default get configmap api-restored -o jsonpath='{.data.status}' 2>/dev/null) || { echo 'ConfigMap default/api-restored not found (or API down)' >&2; exit 1; }
[ "$value" = ok ] || { echo "api-restored status is '$value'" >&2; exit 1; }
