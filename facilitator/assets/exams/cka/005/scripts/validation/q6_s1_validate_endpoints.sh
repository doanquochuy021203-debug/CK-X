#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=catalog-lab
endpoints=$(kubectl --context "$ctx" -n "$ns" get endpointslices -l kubernetes.io/service-name=catalog -o jsonpath='{.items[*].endpoints[?(@.conditions.ready==true)].addresses[0]}' 2>/dev/null) || exit 1
[ -n "$endpoints" ]
