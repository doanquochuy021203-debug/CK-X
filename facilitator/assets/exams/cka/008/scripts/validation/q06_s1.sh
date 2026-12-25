#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 06
dep_json=$(k -n exercise-06 get deployment webapp -o json)
jq -e '
  def is_img($tag): test("^((docker[.]io/)?library/|docker[.]io/)?nginx:" + $tag + "$");
  .spec.replicas == 3 and
  (.status.readyReplicas // 0) == 3 and
  (.status.availableReplicas // 0) == 3 and
  (.status.updatedReplicas // 0) == 3 and
  .spec.strategy.type == "RollingUpdate" and
  .spec.strategy.rollingUpdate.maxSurge == 1 and
  .spec.strategy.rollingUpdate.maxUnavailable == 0 and
  ((.metadata.annotations["kubernetes.io/change-cause"] // "") | length > 0) and
  any(.spec.template.spec.containers[]; .image | is_img("1[.]28"))' <<< "$dep_json"
dep_uid=$(jq -r '.metadata.uid' <<< "$dep_json")
rs_uids=$(k -n exercise-06 get rs -o json | jq -c --arg uid "$dep_uid" '
  [.items[] | select(any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid)) | .metadata.uid]')
k -n exercise-06 get pods -o json | jq -e --argjson rsuids "$rs_uids" '
  def is_img($tag): test("^((docker[.]io/)?library/|docker[.]io/)?nginx:" + $tag + "$");
  ([.items[] | select(
    (.metadata.deletionTimestamp == null) and
    any(.metadata.ownerReferences[]?; .kind == "ReplicaSet" and (.uid as $u | $rsuids | index($u) != null)))] |
    length == 3 and all(.[];
      any(.status.conditions[]; .type == "Ready" and .status == "True") and
      any(.spec.containers[]; .image | is_img("1[.]28"))))'
