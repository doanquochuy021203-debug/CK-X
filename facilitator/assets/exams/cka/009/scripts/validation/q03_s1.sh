#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n staging get role staging-reader -o json | check '
  (.rules | length)>0 and all(.rules[]; .verbs==["list"] and (.resourceNames // [] | length)==0 and
  ((.apiGroups==[""] and .resources==["pods"]) or (.apiGroups==["apps"] and .resources==["deployments"])))'
k -n staging get rolebinding staging-reader -o json | check '.roleRef.kind=="Role" and .roleRef.name=="staging-reader" and (.subjects|length)==1 and .subjects[0].kind=="User" and .subjects[0].name=="dev-user"'
for kind in pods deployments.apps; do k auth can-i list "$kind" -n staging --as=dev-user --quiet; done
