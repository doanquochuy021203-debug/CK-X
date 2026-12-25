#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 33
reset_work
reset_ns exercise-33

k create namespace exercise-33
k create deployment catalog --image=nginx:1.28 --replicas=2 -n exercise-33
k rollout status deployment/catalog -n exercise-33 --timeout=90s
