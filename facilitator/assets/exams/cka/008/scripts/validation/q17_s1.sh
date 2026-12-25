#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 17
k -n exercise-17 get pod broken-app -o json | jq -e '
  (.status.ephemeralContainerStatuses // []) as $statuses |
  .spec.nodeName == "cka-c1-worker" and
  any(.status.conditions[]?; .type == "Ready" and .status == "True") and
  any(.spec.containers[]; .name == "broken-app" and (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))) and
  any(.spec.ephemeralContainers[]?;
    .targetContainerName == "broken-app" and
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")) and
    (.name as $en | any($statuses[]; .name == $en and (.state.running != null or .state.terminated != null)))
  )
' >/dev/null || { echo "broken-app is not Ready on cka-c1-worker with a busybox:1.36 ephemeral container targeting broken-app" >&2; exit 1; }
