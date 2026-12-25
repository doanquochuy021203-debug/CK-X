#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
k get node cka-c2-worker2 -o json | check '.spec.unschedulable and any(.status.conditions[]; .type=="Ready" and .status=="True")'
