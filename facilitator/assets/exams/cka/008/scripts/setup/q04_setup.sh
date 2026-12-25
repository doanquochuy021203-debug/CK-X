#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 04
reset_work
reset_ns exercise-04
k delete clusterrole node-viewer --ignore-not-found --timeout=60s
k delete clusterrolebinding dev-node-access --ignore-not-found --timeout=60s
