#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 19
reset_work
reset_ns exercise-19

# Verify nginx IngressClass prerequisite exists on cka-c1.
k get ingressclass nginx >/dev/null
