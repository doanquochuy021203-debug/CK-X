#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 21
k -n exercise-21 get job cleanup-job -o json | jq -e '
  .spec.completions == 3 and
  .spec.parallelism == 1 and
  (.status.succeeded // 0) == 3 and
  any(.status.conditions[]?; .type == "Complete" and .status == "True") and
  any(.spec.template.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]37$"))'
succeeded_pods=$(k -n exercise-21 get pods -l job-name=cleanup-job -o json | jq -r '[.items[] | select(.status.phase == "Succeeded") | .metadata.name] | .[]')
count=0
for p in $succeeded_pods; do
  pod_log=$(k -n exercise-21 logs "$p")
  grep -Fq 'Cleanup complete' <<< "$pod_log"
  count=$((count + 1))
done
(( count == 3 ))
