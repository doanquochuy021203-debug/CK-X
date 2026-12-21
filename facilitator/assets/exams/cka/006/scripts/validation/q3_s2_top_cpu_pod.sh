#!/usr/bin/env bash
set -u
ctx=cka-c1
answer=$(tr -d '[:space:]' </home/candidate/exam/3/top-cpu.txt 2>/dev/null) || exit 1
printf '%s\n' "$answer" | grep -Eq '^[a-z0-9-]+/[a-z0-9.-]+$' || exit 1
ns=${answer%%/*}; pod=${answer#*/}
[ "$(kubectl --context "$ctx" -n "$ns" get pod "$pod" -o jsonpath='{.metadata.labels.team}' 2>/dev/null)" = analytics ] || exit 1
# Live check: pod-level CPU (sum of its containers), columns NAMESPACE POD CPU MEMORY; CPU converted to millicores.
top_cpu() {
  kubectl --context "$ctx" top pod -A -l team=analytics --no-headers 2>/dev/null | awk '
    NF >= 4 { c = $3; v = c + 0
      if (c ~ /n$/) v = v / 1000000; else if (c ~ /u$/) v = v / 1000; else if (c !~ /m$/) v = v * 1000
      print v, $1 "/" $2 }' | sort -k1,1gr
}
rows=""
for _ in $(seq 1 12); do
  rows=$(top_cpu)
  [ "$(printf '%s\n' "$rows" | grep -c .)" -ge 4 ] && break
  sleep 5
done
[ -n "$rows" ] || exit 1
top=$(printf '%s\n' "$rows" | head -n1 | awk '{print $2}')
[ "$answer" = "$top" ]
