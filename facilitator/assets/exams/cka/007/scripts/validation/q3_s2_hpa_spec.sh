#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=hpa-lab
# HPA search (autoscaling/v2): Deployment search, min 2 max 5, CPU 50% utilization, memory averageValue 100Mi,
# scale-up limited to 2 Pods per 60 s.
h=$(kubectl --context "$ctx" -n "$ns" get horizontalpodautoscalers.v2.autoscaling search -o json 2>/dev/null) \
  || { echo 'hpa hpa-lab/search not found' >&2; exit 1; }
printf '%s' "$h" | jq -e '
  .spec.scaleTargetRef.kind == "Deployment" and .spec.scaleTargetRef.name == "search" and
  .spec.minReplicas == 2 and .spec.maxReplicas == 5' >/dev/null 2>&1 \
  || { echo 'HPA target or replica bounds changed' >&2; exit 1; }
printf '%s' "$h" | jq -e '
  any((.spec.metrics // [])[]; .type == "Resource" and .resource.name == "cpu"
      and .resource.target.type == "Utilization" and .resource.target.averageUtilization == 50)' >/dev/null 2>&1 \
  || { echo 'CPU metric with averageUtilization 50 missing' >&2; exit 1; }
printf '%s' "$h" | jq -e '
  any((.spec.metrics // [])[]; .type == "Resource" and .resource.name == "memory"
      and .resource.target.type == "AverageValue"
      and ((.resource.target.averageValue // "") as $v | $v == "100Mi" or $v == "104857600"))' >/dev/null 2>&1 \
  || { echo 'memory metric with averageValue 100Mi missing' >&2; exit 1; }
# Scale-up: a Pods/2/60s policy that really bounds the rate (the only policy, or selectPolicy Min); not Disabled.
printf '%s' "$h" | jq -e '
  (.spec.behavior.scaleUp // null) as $u | $u != null and
  ($u.selectPolicy // "Max") != "Disabled" and
  any(($u.policies // [])[]; .type == "Pods" and .value == 2 and .periodSeconds == 60) and
  ((($u.policies // []) | length) == 1 or ($u.selectPolicy // "Max") == "Min")' >/dev/null 2>&1 \
  || { echo 'behavior.scaleUp must allow at most 2 Pods per 60 seconds' >&2; exit 1; }
exit 0
