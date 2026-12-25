#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 16

[[ -s "$work/hpa-scaled.json" ]]

# Require live healthy HPA and active CPU metrics (independent of Event TTL).
live_hpa=$(k -n exercise-16 get hpa -o json | jq -ce '
  [.items[] | select(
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
      (.resource.current.averageUtilization | type == "number")) and
    (.status.lastScaleTime // "") != "")] | .[0] // empty')

[[ -n "$live_hpa" ]]
live_name=$(jq -r '.metadata.name' <<<"$live_hpa")
live_uid=$(jq -r '.metadata.uid' <<<"$live_hpa")

# Verify saved scale-up snapshot came from this exact live HPA and captured >1 replica scaling.
jq -e --arg name "$live_name" --arg uid "$live_uid" '
  .kind == "HorizontalPodAutoscaler" and
  .metadata.name == $name and
  .metadata.namespace == "exercise-16" and
  .metadata.uid == $uid and
  ((.metadata.resourceVersion // "") | test("^[0-9]+$")) and
  .spec.scaleTargetRef.kind == "Deployment" and
  .spec.scaleTargetRef.name == "load-app" and
  (.status.lastScaleTime // "") != "" and
  ((.status.currentReplicas // 0) > 1 or (.status.desiredReplicas // 0) > 1) and
  any(.status.currentMetrics[]?;
    .type == "Resource" and
    .resource.name == "cpu" and
    (.resource.current.averageUtilization | type == "number"))' "$work/hpa-scaled.json" >/dev/null
