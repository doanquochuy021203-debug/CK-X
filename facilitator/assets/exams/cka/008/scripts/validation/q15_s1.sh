#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 15

k get namespace exercise-15 >/dev/null

k -n exercise-15 get deployment web -o json | jq -e '
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2 and
  (.status.availableReplicas // 0) == 2 and
  any(.spec.template.spec.containers[];
    .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$"))' >/dev/null

k -n exercise-15 get service web-svc -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  any(.spec.ports[]; .port == 80 and (.protocol // "TCP") == "TCP")' >/dev/null

k -n exercise-15 get endpointslices -l kubernetes.io/service-name=web-svc -o json | jq -e '
  any(.items[].ports[]?; .port == 80 and (.protocol // "TCP") == "TCP") and
  ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | length) == 2' >/dev/null
