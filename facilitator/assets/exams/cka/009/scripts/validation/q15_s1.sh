#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n batch get job date-report -o json | check '.spec | .completions==3 and .parallelism==1 and .template.spec.restartPolicy=="Never" and any(.template.spec.containers[]; .image=="busybox:1.36" and ((.command // []) + (.args // []))==["sh","-c","sleep 5; date"])'
