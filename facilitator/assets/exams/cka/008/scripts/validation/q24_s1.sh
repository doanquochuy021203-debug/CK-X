#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 24
k get namespace exercise-24 >/dev/null
k get priorityclass critical-priority -o json | jq -e '
  .value == 999999999 and
  .description == "Critical workload" and
  ((.globalDefault // false) == false)'
