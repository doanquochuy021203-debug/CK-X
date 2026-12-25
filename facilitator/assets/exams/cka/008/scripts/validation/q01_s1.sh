#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 01
[[ -s $work/ip ]]
k -n exercise-01 get pod web -o json | jq -e --arg ip "$(xargs < "$work/ip")" '
  .status.podIP == $ip and any(.status.conditions[]; .type=="Ready" and .status=="True") and
  (.metadata.labels | .app=="web" and .version=="v1" and (has("tier") | not)) and
  any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))'
