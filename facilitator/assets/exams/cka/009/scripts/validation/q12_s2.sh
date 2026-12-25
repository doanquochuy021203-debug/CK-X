#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
uid=$(k -n ops get cronjob db-cleanup -o jsonpath='{.metadata.uid}')
k -n ops get job db-cleanup-manual -o json | check --arg uid "$uid" 'any(.metadata.ownerReferences[]?; .uid==$uid) and any(.status.conditions[]?; .type=="Complete" and .status=="True")'
k -n ops logs job/db-cleanup-manual | grep -Fx cleanup
