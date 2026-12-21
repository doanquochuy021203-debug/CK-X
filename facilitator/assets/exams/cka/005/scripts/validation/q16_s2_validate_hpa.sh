#!/usr/bin/env bash
set -u
api=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.apiVersion}' 2>/dev/null) || exit 1
min=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.spec.minReplicas}') || exit 1
max=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.spec.maxReplicas}') || exit 1
cpu=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.spec.metrics[?(@.resource.name=="cpu")].resource.target.averageUtilization}') || exit 1
window=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.spec.behavior.scaleDown.stabilizationWindowSeconds}') || exit 1
active=$(kubectl --context cka-c1 -n rollout-lab get hpa api -o jsonpath='{.status.conditions[?(@.type=="ScalingActive")].status}') || exit 1
[ "$api" = "autoscaling/v2" ] && [ "$min" = "2" ] && [ "$max" = "6" ] && [ "$cpu" = "60" ] && [ "$window" = "120" ] && [ "$active" = "True" ]
