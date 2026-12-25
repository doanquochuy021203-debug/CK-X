#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 25
reset_work
reset_ns exercise-25
k delete pv local-pv-1 --ignore-not-found --timeout=120s
k delete storageclass local-storage --ignore-not-found --timeout=60s
ckx-node cka-c1-worker2 'rm -rf /tmp/k8s-pv'
