#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 02
ready exercise-02 logger
k -n exercise-02 get pod logger -o json | jq -e '
  def cmd_str: ((.command // []) + (.args // [])) | map(tostring) | join(" ");
  any(.spec.initContainers[]?;
    .name == "log-agent" and
    .restartPolicy == "Always" and
    (cmd_str | test("tail\\b.*(-F|--follow=name\\b)")) and
    (cmd_str | test("/var/log/app/app[.]log"))) and
  (all(.spec.containers[]?; .name != "log-agent")) and
  any(.status.initContainerStatuses[]?;
    .name == "log-agent" and
    .started == true and
    .ready == true and
    (.state.running != null)) and
  any(.status.containerStatuses[]?;
    .name == "app" and
    .ready == true and
    (.state.running != null))'
