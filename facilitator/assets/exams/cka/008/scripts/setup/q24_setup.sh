#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 24
reset_work
reset_ns exercise-24
k delete priorityclass critical-priority --ignore-not-found --timeout=60s
