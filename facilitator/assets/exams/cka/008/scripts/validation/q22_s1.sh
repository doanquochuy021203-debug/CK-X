#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 22
k get priorityclass high-priority -o json | jq -e '
  .value == 1000 and
  (.preemptionPolicy // "PreemptLowerPriority") == "PreemptLowerPriority" and
  ((.globalDefault // false) == false)'
k get priorityclass low-priority -o json | jq -e '
  .value == 10 and
  .preemptionPolicy == "Never" and
  ((.globalDefault // false) == false)'
