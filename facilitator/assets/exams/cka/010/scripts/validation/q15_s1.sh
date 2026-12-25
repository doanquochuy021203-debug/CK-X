#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n batch-jobs get quota batch-jobs-quota -o json | jq -e '
  .spec.hard["requests.cpu"]=="10" and .spec.hard["requests.memory"]=="20Gi"' >/dev/null
k -n batch-jobs get limitrange batch-jobs-limits -o json | jq -e '
  any(.spec.limits[]; .type=="Container" and .min.cpu=="500m" and .min.memory=="256Mi" and .max.cpu=="4" and .max.memory=="8Gi")' >/dev/null
k -n batch-jobs get pods -o json | jq -e '.items|length==0' >/dev/null
trial() {
  jq -n --arg cpu "$1" --arg memory "$2" --argjson count "$3" '
    {cpu:$cpu,memory:$memory} as $r |
    {apiVersion:"v1", kind:"Pod", metadata:{name:"batch-check"}, spec:{containers:
      [range($count) | {name:("check-"+tostring),image:"busybox:1.36",resources:{requests:$r,limits:$r}}]}}' |
    k -n batch-jobs create --dry-run=server -f -
}
trial 1 1Gi 1
if error=$(trial 5 9Gi 1 2>&1); then exit 1; fi
grep -Eqi 'maximum.*(cpu|memory)' <<<"$error"
# Three individually valid containers exceed both aggregate budgets.
if error=$(trial 4 8Gi 3 2>&1); then exit 1; fi
grep -F 'exceeded quota: batch-jobs-quota' <<<"$error"
