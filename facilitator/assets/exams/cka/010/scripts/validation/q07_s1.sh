#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k get priorityclass critical-workload standard-workload -o json | jq -e '
  .items | length==2 and all(.[]; .globalDefault!=true and .preemptionPolicy=="PreemptLowerPriority" and
    .value==(if .metadata.name=="critical-workload" then 1000 else 100 end))' >/dev/null
