#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 22
reset_work
reset_ns exercise-22
k delete priorityclass high-priority low-priority --ignore-not-found --timeout=60s
