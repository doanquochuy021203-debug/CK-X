#!/usr/bin/env bash
set -u
ctx=cka-c1
answer=$(tr -d '[:space:]' </home/candidate/exam/3/top-memory.txt 2>/dev/null) || exit 1
printf '%s\n' "$answer" | grep -Eq '^[a-z0-9-]+/[a-z0-9.-]+/[a-z0-9-]+$' || exit 1
ns=${answer%%/*}; rest=${answer#*/}; pod=${rest%%/*}
[ "$(kubectl --context "$ctx" -n "$ns" get pod "$pod" -o jsonpath='{.metadata.labels.team}' 2>/dev/null)" = analytics ] || exit 1
# Live check: the recorded container must still be the top memory container of all team=analytics pods.
# Columns: NAMESPACE POD CONTAINER CPU MEMORY; memory converted to Mi before sorting.
top_mem() {
  kubectl --context "$ctx" top pod -A -l team=analytics --containers --no-headers 2>/dev/null | awk '
    NF >= 5 { m = $5; v = m + 0
      if (m ~ /Ki$/) v = v / 1024; else if (m ~ /Gi$/) v = v * 1024; else if (m !~ /Mi$/) v = v / 1048576
      print v, $1 "/" $2 "/" $3 }' | sort -k1,1gr
}
rows=""
for _ in $(seq 1 12); do
  rows=$(top_mem)
  [ "$(printf '%s\n' "$rows" | grep -c .)" -ge 10 ] && break
  sleep 5
done
[ -n "$rows" ] || exit 1
top=$(printf '%s\n' "$rows" | head -n1 | awk '{print $2}')
[ "$answer" = "$top" ]
