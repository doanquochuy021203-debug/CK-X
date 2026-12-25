#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 16

k get apiservices v1beta1.metrics.k8s.io -o json | jq -e '
  any(.status.conditions[]?; .type == "Available" and .status == "True")' >/dev/null

k top pods -n exercise-16 --no-headers | grep -Eq '^load-app-[^[:space:]]+[[:space:]]+[0-9]+m'

k -n exercise-16 get hpa -o json | jq -e '
  any(.items[];
    .spec.scaleTargetRef.kind == "Deployment" and
    .spec.scaleTargetRef.name == "load-app" and
    (.spec.minReplicas // 1) == 1 and
    .spec.maxReplicas == 5 and
    any(.spec.metrics[]?;
      .type == "Resource" and
      .resource.name == "cpu" and
      .resource.target.type == "Utilization" and
      .resource.target.averageUtilization == 50) and
    any(.status.conditions[]?; .type == "ScalingActive" and .status == "True") and
    any(.status.currentMetrics[]?;
      .type == "Resource" and
      .resource.name == "cpu" and
      (.resource.current.averageUtilization | type == "number")))' >/dev/null
