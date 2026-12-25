#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 17
reset_work
reset_ns exercise-17
dbg_pods=$(k -n default get pods -o json | jq -r '.items[] | select(.metadata.name | startswith("node-debugger-cka-c1-worker")) | .metadata.name' 2>/dev/null || true)
for p in $dbg_pods; do
  k -n default delete pod "$p" --ignore-not-found --timeout=60s >/dev/null 2>&1 || true
done
