#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 12
[[ -s "$work/pvc-bound.json" ]]
pvc_uid=$(jq -r '.metadata.uid // empty' "$work/pvc-bound.json")
[[ -n "$pvc_uid" ]]
k get namespace exercise-12 >/dev/null
pod_err=$(k -n exercise-12 get pod storage-consumer 2>&1 || true)
grep -qi 'not found' <<< "$pod_err"
pvc_err=$(k -n exercise-12 get pvc my-pvc 2>&1 || true)
grep -qi 'not found' <<< "$pvc_err"
k get pv my-pv -o json | jq -e --arg uid "$pvc_uid" '
  .status.phase == "Released" and
  .spec.persistentVolumeReclaimPolicy == "Retain" and
  .spec.claimRef.name == "my-pvc" and
  .spec.claimRef.namespace == "exercise-12" and
  .spec.claimRef.uid == $uid'
