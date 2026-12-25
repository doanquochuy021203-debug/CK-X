#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
file=/tmp/exam/configmap-audit.json
[[ -s $file ]]
ckx-node cka-c1-control-plane cat /var/log/kubernetes/audit.log | check -s --slurpfile answer "$file" '
  [.[] | select(.stage=="ResponseComplete" and .verb=="get" and
    .objectRef.resource=="configmaps" and .objectRef.namespace=="default" and
    (.user.username | startswith("system:serviceaccount:default:")))] |
  max_by(.requestReceivedTimestamp) | select(.!=null) |
  {user:.user.username, configMap:.objectRef.name, code:.responseStatus.code, time:.requestReceivedTimestamp} |
  [$answer[]] == [.]'
