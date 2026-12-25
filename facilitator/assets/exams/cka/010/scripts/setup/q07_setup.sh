#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
rm -f /tmp/exam/priority.txt
remove -n default pods critical-1 critical-2 standard-1 --grace-period=0
remove priorityclass critical-workload standard-workload
