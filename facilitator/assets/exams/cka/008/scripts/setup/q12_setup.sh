#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 12
reset_work
reset_ns exercise-12
k delete pv my-pv --ignore-not-found --timeout=120s
ckx-node cka-c1-worker 'rm -rf /data/exercise-12'
ckx-node cka-c1-worker2 'rm -rf /data/exercise-12'
