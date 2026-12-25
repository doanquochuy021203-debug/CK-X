#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 02
ready exercise-02 logger
k -n exercise-02 get pod logger -o json | jq -e '
  def is_busybox136: test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$");
  def has_mount($v; $p): any(.volumeMounts[]?; .name == $v and (.mountPath | rtrimstr("/")) == $p);
  any(.spec.volumes[]?; .name == "log-volume" and has("emptyDir")) and
  any(.spec.initContainers[]?; .name == "log-agent" and (.image | is_busybox136) and has_mount("log-volume"; "/var/log/app")) and
  any(.spec.containers[]?; .name == "app" and (.image | is_busybox136) and has_mount("log-volume"; "/var/log/app")) and
  ((.spec.initContainers | length) == 1) and
  ((.spec.containers | length) == 1)'
