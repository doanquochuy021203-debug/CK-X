#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=monitoring-lab
answer=$(tr -d '[:space:]' </home/candidate/exam/4/pod.txt 2>/dev/null) || exit 1
[ -n "$answer" ] || exit 1
[ "$(kubectl --context "$ctx" -n "$ns" get pod "$answer" -o jsonpath='{.metadata.labels.tier}' 2>/dev/null)" = backend ] || exit 1
top=$(kubectl --context "$ctx" -n "$ns" top pod -l tier=backend --sort-by=cpu --no-headers 2>/dev/null | head -n1 | awk '{print $1}') || exit 1
[ -n "$top" ] && [ "$answer" = "$top" ]
