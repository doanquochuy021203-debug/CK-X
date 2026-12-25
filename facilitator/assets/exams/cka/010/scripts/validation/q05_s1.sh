#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ -s /tmp/exam/api.txt ]]
user=system:serviceaccount:default:report-poller
expected=$(audit | jq -ser --arg user "$user" '
  [.[]|select(.user.username==$user and .verb=="get" and .objectRef.resource=="configmaps" and .objectRef.namespace=="default" and
      (.responseStatus.code==403 or .responseStatus.code==404))] |
  group_by([.responseStatus.code,.objectRef.name]) | map(select(length>=5)|.[0]) | select(length==2) |
  "user=\($user)\ncodes=\(.[0].responseStatus.code),\(.[1].responseStatus.code)\nfirst=\(.[0].objectRef.name)\nsecond=\(.[1].objectRef.name)"')
[[ $(head -n 4 /tmp/exam/api.txt) == "$expected" ]]
