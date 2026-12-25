#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
job=$(k -n batch get job date-report -o json)
check '.status.succeeded==3 and any(.status.conditions[]; .type=="Complete" and .status=="True")' <<< "$job"
uid=$(jq -r .metadata.uid <<< "$job")
pods=$(k -n batch get pods -l batch.kubernetes.io/job-name=date-report -o json | jq -er --arg uid "$uid" '
  [.items[] | select(.status.phase=="Succeeded" and any(.metadata.ownerReferences[]; .uid==$uid)) | .metadata.name] | select(length==3) | .[]')
while read -r pod; do
  k -n batch logs "$pod" | grep -E '[0-9]{2}:[0-9]{2}:[0-9]{2} .* [0-9]{4}$'
done <<< "$pods"
