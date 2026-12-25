#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
k get node cka-c2-worker -o json | check 'any(.status.conditions[]; .type=="Ready" and .status=="True")'
