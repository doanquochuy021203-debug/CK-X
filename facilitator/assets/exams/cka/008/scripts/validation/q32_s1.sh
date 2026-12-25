#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 32

k -n exercise-32 get deployment payments -o json | jq -e '
  .metadata.generation == 1 and
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2 and
  .spec.selector.matchLabels.app == "payments" and
  .spec.template.metadata.labels.app == "payments" and
  any(.spec.template.spec.containers[];
    .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$"))' >/dev/null

k -n exercise-32 get service payments -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  .spec.selector.app == "payments" and
  any(.spec.ports[]; .port == 80 and (.targetPort == 80 or .targetPort == "80") and (.protocol // "TCP") == "TCP")' >/dev/null
