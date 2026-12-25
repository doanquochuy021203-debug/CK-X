#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 16
reset_work
reset_ns exercise-16

# Verify metrics-server prerequisite is available on cka-c1.
ok=0
for _ in $(seq 1 30); do
  if k get apiservices v1beta1.metrics.k8s.io -o json 2>/dev/null | jq -e 'any(.status.conditions[]?; .type=="Available" and .status=="True")' >/dev/null; then
    ok=1
    break
  fi
  sleep 2
done
[[ "$ok" -eq 1 ]]
