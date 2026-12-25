#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 22
ready exercise-22 critical-app
ready exercise-22 background-job
k -n exercise-22 get pod critical-app -o json | jq -e '
  .spec.priorityClassName == "high-priority" and
  .spec.priority == 1000 and
  any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$"))'
k -n exercise-22 get pod background-job -o json | jq -e '
  .spec.priorityClassName == "low-priority" and
  .spec.priority == 10 and
  any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]37$"))'
