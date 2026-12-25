#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 32
reset_work
reset_ns exercise-32

k create namespace exercise-32
k create deployment payments --image=nginx:1.28 --replicas=2 -n exercise-32
k expose deployment payments --name=payments --type=ClusterIP --port=80 --target-port=80 -n exercise-32
k patch service payments -n exercise-32 --type=merge -p '{"spec":{"selector":{"app":"payment"}}}'
k run netcheck -n exercise-32 --image=busybox:1.36 --image-pull-policy=IfNotPresent --restart=Never --command -- sleep 3600

k rollout status deployment/payments -n exercise-32 --timeout=90s
k wait pod/netcheck -n exercise-32 --for=condition=Ready --timeout=90s
