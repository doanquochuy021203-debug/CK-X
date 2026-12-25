#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 12
[[ -s "$work/pvc-bound.json" && -s "$work/pod-after.json" && -s "$work/test-after.txt" ]]
saved=$(tr -d '\r' < "$work/test-after.txt" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
[[ "$saved" == "data persists" ]]
live=$(ckx-node cka-c1-worker 'cat /data/exercise-12/test.txt' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
[[ "$live" == "data persists" ]]
