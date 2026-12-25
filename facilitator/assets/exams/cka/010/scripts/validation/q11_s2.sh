#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
[[ $(cat /tmp/exam/pdb.txt) == $'allowed=2\nminimum=8\nblocked=pdb\nresume=replacement-ready' ]]
k get node cka-c1-worker2 -o json | jq -e '.spec.unschedulable!=true' >/dev/null
audit | jq -se --slurpfile names /tmp/exam/.web-pods '
  [.[] | select(.objectRef.resource=="pods" and .objectRef.subresource=="eviction" and .objectRef.namespace=="apps") |
    select(.objectRef.name as $pod | $names[0]|index($pod)) | .responseStatus.code] |
  any(.[]; .>=200 and .<300) and any(.[]; .==429)' >/dev/null
