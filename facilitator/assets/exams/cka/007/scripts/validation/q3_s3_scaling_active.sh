#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=hpa-lab
# Fail fast: without CPU requests the HPA can never compute CPU utilization.
cpu=$(kubectl --context "$ctx" -n "$ns" get deployment search -o jsonpath='{.spec.template.spec.containers[?(@.name=="search")].resources.requests.cpu}' 2>/dev/null)
[ -n "$cpu" ] || { echo 'container search has no CPU request' >&2; exit 1; }
kubectl --context "$ctx" -n "$ns" get horizontalpodautoscalers.v2.autoscaling search >/dev/null 2>&1 || { echo 'hpa hpa-lab/search not found' >&2; exit 1; }
# Metrics of new Pods arrive late (metrics-server + HPA sync): wait up to 90 s for ScalingActive=True with a CPU current metric.
check() {
  kubectl --context "$ctx" -n "$ns" get horizontalpodautoscalers.v2.autoscaling search -o json 2>/dev/null | jq -e '
    any((.status.conditions // [])[]; .type == "ScalingActive" and .status == "True") and
    any((.status.currentMetrics // [])[]; .type == "Resource" and .resource.name == "cpu"
        and (.resource.current.averageUtilization // null) != null)' >/dev/null 2>&1
}
deadline=$((SECONDS + 90))
until check; do
  [ "$SECONDS" -lt "$deadline" ] || { echo 'HPA is not ScalingActive=True with a current CPU metric' >&2; exit 1; }
  sleep 5
done
exit 0
