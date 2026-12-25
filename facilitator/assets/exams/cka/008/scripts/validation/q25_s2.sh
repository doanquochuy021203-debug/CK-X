#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 25
[[ -s "$work/pvc-pending.json" ]]
jq -e '
  def bytes:
    if endswith("Ki") then rtrimstr("Ki") | tonumber * 1024
    elif endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576
    elif endswith("Gi") then rtrimstr("Gi") | tonumber * 1073741824
    elif endswith("Ti") then rtrimstr("Ti") | tonumber * 1099511627776
    elif endswith("K") or endswith("k") then .[:-1] | tonumber * 1000
    elif endswith("M") then rtrimstr("M") | tonumber * 1000000
    elif endswith("G") then rtrimstr("G") | tonumber * 1000000000
    else tonumber end;
  .kind == "PersistentVolumeClaim" and
  .metadata.name == "local-pvc" and
  .metadata.namespace == "exercise-25" and
  .spec.storageClassName == "local-storage" and
  .spec.accessModes == ["ReadWriteOnce"] and
  (.spec.resources.requests.storage | bytes) == 1073741824 and
  ((.spec.volumeName // "") == "") and
  .status.phase == "Pending"' "$work/pvc-pending.json"
pending_uid=$(jq -r '.metadata.uid // empty' "$work/pvc-pending.json")
[[ -n "$pending_uid" ]]
k -n exercise-25 get pvc local-pvc -o json | jq -e --arg uid "$pending_uid" '
  .metadata.uid == $uid and
  .status.phase == "Bound" and
  .spec.volumeName == "local-pv-1"'
