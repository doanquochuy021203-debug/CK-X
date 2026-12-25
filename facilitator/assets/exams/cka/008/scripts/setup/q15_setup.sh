#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 15
reset_work
reset_ns exercise-15

# Verify GatewayClass prerequisite is available and accepted on cka-c1.
ok=0
for _ in $(seq 1 30); do
  if k get gatewayclass envoy -o json 2>/dev/null | jq -e 'any(.status.conditions[]?; .type=="Accepted" and .status=="True")' >/dev/null; then
    ok=1
    break
  fi
  sleep 2
done
[[ "$ok" -eq 1 ]]
