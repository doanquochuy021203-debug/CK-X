#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 13
h() { helm --kube-context "$context" -n exercise-13 "$@"; }
h history web -o json | jq -e 'last | .revision>=3 and .status=="deployed" and (.description|test("rollback to 1$";"i"))'
k -n exercise-13 get deploy -l app.kubernetes.io/instance=web -o json | jq -e '
  any(.items[]; .spec.replicas==2 and .status.readyReplicas==2 and .status.updatedReplicas==2 and
    .status.observedGeneration==.metadata.generation and
    any(.spec.template.spec.containers[]; .image|endswith("bitnamilegacy/nginx:1.27.3-debian-12-r5")))'
