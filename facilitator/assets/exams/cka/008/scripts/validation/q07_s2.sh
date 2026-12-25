#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 07
[[ -s "$work/sts-3.json" && -s "$work/pods-3.json" && -s "$work/mysql-1-after.json" && -s "$work/sts-4.json" && -s "$work/sts-2.json" ]]
sts_uid=$(jq -r '.metadata.uid // empty' "$work/sts-3.json")
sts3_gen=$(jq -r '.metadata.generation // 0' "$work/sts-3.json")
old_uid=$(jq -r '.items[] | select(.metadata.name == "mysql-1") | .metadata.uid // empty' "$work/pods-3.json")
old_ts=$(jq -r '.items[] | select(.metadata.name == "mysql-1") | .metadata.creationTimestamp // empty' "$work/pods-3.json")
[[ -n "$sts_uid" && -n "$old_uid" && -n "$old_ts" ]]
jq -e --arg suid "$sts_uid" --arg ouid "$old_uid" --arg ots "$old_ts" '
  .kind == "Pod" and
  .metadata.name == "mysql-1" and
  .metadata.namespace == "exercise-07" and
  .metadata.uid != $ouid and
  ((.metadata.creationTimestamp | fromdateiso8601) >= ($ots | fromdateiso8601)) and
  any(.metadata.ownerReferences[]?; .kind == "StatefulSet" and .name == "mysql" and .uid == $suid) and
  any(.status.conditions[]?; .type == "Ready" and .status == "True") and
  any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$")) and
  any(.spec.volumes[]?; .persistentVolumeClaim.claimName == "data-mysql-1")' "$work/mysql-1-after.json"
jq -e --arg suid "$sts_uid" --argjson g3 "$sts3_gen" '
  .kind == "StatefulSet" and
  .metadata.name == "mysql" and
  .metadata.namespace == "exercise-07" and
  .metadata.uid == $suid and
  .metadata.generation > $g3 and
  .spec.replicas == 4 and
  (.status.readyReplicas // 0) == 4' "$work/sts-4.json"
sts4_gen=$(jq -r '.metadata.generation // 0' "$work/sts-4.json")
jq -e --arg suid "$sts_uid" --argjson g4 "$sts4_gen" '
  .kind == "StatefulSet" and
  .metadata.name == "mysql" and
  .metadata.namespace == "exercise-07" and
  .metadata.uid == $suid and
  .metadata.generation > $g4 and
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2' "$work/sts-2.json"
