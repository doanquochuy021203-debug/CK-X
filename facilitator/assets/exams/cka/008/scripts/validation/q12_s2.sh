#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 12
[[ -s "$work/pod-before.json" && -s "$work/pod-after.json" ]]
check_pod() {
  jq -e '
    ([.spec.volumes[]? | select(.persistentVolumeClaim.claimName == "my-pvc") | .name]) as $vols |
    .kind == "Pod" and
    .metadata.name == "storage-consumer" and
    .metadata.namespace == "exercise-12" and
    .spec.nodeName == "cka-c1-worker" and
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    any(.spec.containers[];
      (.image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$")) and
      any(.volumeMounts[]?; (.name as $n | $vols | index($n) != null) and (.mountPath | rtrimstr("/")) == "/data"))' "$1"
}
check_pod "$work/pod-before.json"
check_pod "$work/pod-after.json"
uid1=$(jq -r '.metadata.uid // empty' "$work/pod-before.json")
uid2=$(jq -r '.metadata.uid // empty' "$work/pod-after.json")
ts1=$(jq -r '.metadata.creationTimestamp // empty' "$work/pod-before.json")
ts2=$(jq -r '.metadata.creationTimestamp // empty' "$work/pod-after.json")
[[ -n "$uid1" && -n "$uid2" && "$uid1" != "$uid2" ]]
jq -n -e --arg t1 "$ts1" --arg t2 "$ts2" '($t2 | fromdateiso8601) >= ($t1 | fromdateiso8601)'
