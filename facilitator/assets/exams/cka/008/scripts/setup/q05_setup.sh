#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 05
reset_work
reset_ns exercise-05
k create namespace exercise-05
k -n exercise-05 run frontend --image=busybox:1.36 --labels=role=frontend --command -- sleep 3600
k -n exercise-05 run backend --image=nginx:1.27 --labels=role=backend
k -n exercise-05 run attacker --image=busybox:1.36 --labels=role=attacker --command -- sleep 3600
k -n exercise-05 wait --for=condition=Ready pod/frontend pod/backend pod/attacker --timeout=150s
