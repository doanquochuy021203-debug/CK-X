#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 20
reset_work
reset_ns exercise-20 exercise-20-baseline exercise-20-audit

# Verify Metadata audit log prerequisite exists on cka-c1-control-plane.
ckx-node cka-c1-control-plane 'test -f /var/log/kubernetes/audit.log'
