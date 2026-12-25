#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n ops get cronjob db-cleanup -o json | check '.spec | .schedule=="*/5 * * * *" and .suspend!=true and .concurrencyPolicy=="Forbid" and .jobTemplate.spec.backoffLimit==2 and any(.jobTemplate.spec.template.spec.containers[]; .image=="busybox:1.36" and ((.command // []) + (.args // []))==["sh","-c","echo cleanup; date"])'
