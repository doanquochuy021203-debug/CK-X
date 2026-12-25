#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n prod get hpa web-app-hpa -o json | check '.spec | .minReplicas==2 and .maxReplicas==8 and .scaleTargetRef.kind=="Deployment" and .scaleTargetRef.name=="web-app" and (.metrics|length)==1 and .metrics[0].type=="Resource" and .metrics[0].resource.name=="cpu" and .metrics[0].resource.target.type=="Utilization" and .metrics[0].resource.target.averageUtilization==60'
