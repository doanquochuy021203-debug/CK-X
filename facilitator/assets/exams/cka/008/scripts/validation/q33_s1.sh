#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 33

k -n exercise-33 get deployment catalog -o json | jq -e '
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2 and
  any(.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$")) and
    any(.ports[]?;
      .name == "web" and
      .containerPort == 80 and
      (.protocol // "TCP") == "TCP"))' >/dev/null
