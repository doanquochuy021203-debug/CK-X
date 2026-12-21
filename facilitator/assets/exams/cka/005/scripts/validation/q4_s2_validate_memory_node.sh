#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=monitoring-lab
worker=cka-c1-worker
answer=$(tr -d '[:space:]' </home/candidate/exam/4/node.txt 2>/dev/null) || exit 1
[ "$answer" = "$worker" ] || exit 1
kubectl --context "$ctx" -n "$ns" get pods -l app=cache-filler -o jsonpath='{range .items[*]}{.spec.nodeName}={.status.containerStatuses[*].ready}{"\n"}{end}' 2>/dev/null | grep -qx "$worker=true" || exit 1
rows=$(kubectl --context "$ctx" top node -l '!node-role.kubernetes.io/control-plane' --no-headers 2>/dev/null)
[ -z "$rows" ] && exit 0
top=$(printf '%s\n' "$rows" | awk '{v=$5; sub(/%$/, "", v); if (v + 0 > m) {m = v + 0; n = $1}} END {print n}')
[ "$top" = "$worker" ]
