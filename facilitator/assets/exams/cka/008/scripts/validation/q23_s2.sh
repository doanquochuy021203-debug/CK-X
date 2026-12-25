#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 23
[[ -s "$work/calculation.txt" ]]
calc=$(tr -d '\r' < "$work/calculation.txt")
nonblank=$(grep -cve '^[[:space:]]*$' <<< "$calc" || true)
(( nonblank >= 4 ))
grep -Fq 'cka-c1-worker2' <<< "$calc"
worker1_only=$(sed 's/cka-c1-worker2//g' <<< "$calc")
grep -Fq 'cka-c1-worker' <<< "$worker1_only"
grep -Eqi 'allocatable' <<< "$calc"
grep -Eqi 'cpu' <<< "$calc"
grep -Eqi 'mem(ory)?|Mi|Gi' <<< "$calc"
grep -Eqi 'allocated|used|available|remaining|free' <<< "$calc"
grep -Eq '([[:space:](]|^)3([[:space:])/]|$|[^0-9])' <<< "$calc"
grep -Eq '[/*=]|per[- ]pod|replica' <<< "$calc"
live_cpu=$(k -n exercise-23 get deployment web -o jsonpath='{.spec.template.spec.containers[0].resources.requests.cpu}')
live_mem=$(k -n exercise-23 get deployment web -o jsonpath='{.spec.template.spec.containers[0].resources.requests.memory}')
[[ -n "$live_cpu" && -n "$live_mem" ]]
live_cpu_m=$(jq -n -r --arg v "$live_cpu" 'if ($v|endswith("m")) then ($v|rtrimstr("m")|tonumber) else (($v|tonumber)*1000) end | floor')
live_cpu_c=$(jq -n -r --argjson m "$live_cpu_m" '$m / 1000')
live_mem_mi=$(jq -n -r --arg v "$live_mem" '
  if ($v|endswith("Ki")) then (($v|rtrimstr("Ki")|tonumber)/1024)
  elif ($v|endswith("Mi")) then ($v|rtrimstr("Mi")|tonumber)
  elif ($v|endswith("Gi")) then (($v|rtrimstr("Gi")|tonumber)*1024)
  elif ($v|endswith("Ti")) then (($v|rtrimstr("Ti")|tonumber)*1048576)
  elif ($v|endswith("K") or endswith("k")) then (($v[:-1]|tonumber)*1000/1048576)
  elif ($v|endswith("M")) then (($v|rtrimstr("M")|tonumber)*1000000/1048576)
  elif ($v|endswith("G")) then (($v|rtrimstr("G")|tonumber)*1000000000/1048576)
  else (($v|tonumber)/1048576) end | floor')
live_cpu_c_re=${live_cpu_c//./\\.}
grep -Fqi "$live_cpu" <<< "$calc" || grep -Eq "(^|[^0-9.])${live_cpu_m}[[:space:]]*m([^a-zA-Z]|$)" <<< "$calc" || grep -Eq "(^|[^0-9.])${live_cpu_c_re}([^0-9.]|$)" <<< "$calc"
grep -Fqi "$live_mem" <<< "$calc" || grep -Eqi "(^|[^0-9.])${live_mem_mi}[[:space:]]*(Mi|MiB|M)([^a-zA-Z]|$)" <<< "$calc"
