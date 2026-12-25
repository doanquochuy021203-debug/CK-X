#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k get ns restricted -o json | check '.metadata.labels | .["pod-security.kubernetes.io/enforce"]=="restricted" and .["pod-security.kubernetes.io/audit"]=="baseline"'
