#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n prod get hpa web-app-hpa -o name
active() {
  k -n prod get hpa web-app-hpa -o json | check '.spec.scaleTargetRef.name=="web-app" and any(.status.conditions[]?; .type=="ScalingActive" and .status=="True") and any(.status.currentMetrics[]?; .resource.name=="cpu" and (.resource.current.averageUtilization | type)=="number")'
}
retry 32 active
