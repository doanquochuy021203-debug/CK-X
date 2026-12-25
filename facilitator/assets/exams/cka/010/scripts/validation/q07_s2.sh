#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ $(cat /tmp/exam/priority.txt) == $'first=critical-workload\npreempts=standard-workload' ]]
k -n default get pods critical-1 critical-2 standard-1 -o json | jq -e '
  .items | length==3 and all(.[]; .spec.containers[0].image=="registry.k8s.io/pause:3.10" and
    any(.status.conditions[]?; .type=="Ready" and .status=="True") and
    (if .metadata.name=="standard-1" then .spec.priorityClassName=="standard-workload" and .spec.priority==100
     else .spec.priorityClassName=="critical-workload" and .spec.priority==1000 end))' >/dev/null
