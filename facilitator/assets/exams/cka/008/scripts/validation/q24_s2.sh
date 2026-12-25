#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 24
crit_dep=$(k -n exercise-24 get deployment critical-app -o json)
jq -e '
  .spec.replicas == 1 and
  (.status.readyReplicas // 0) == 1 and
  .spec.template.spec.priorityClassName == "critical-priority" and
  any(.spec.template.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$"))' <<< "$crit_dep"
crit_uid=$(jq -r '.metadata.uid' <<< "$crit_dep")
crit_rev=$(jq -r '.metadata.annotations["deployment.kubernetes.io/revision"] // "0"' <<< "$crit_dep")
[[ "$crit_rev" =~ ^[0-9]+$ ]] && (( crit_rev >= 2 ))
rs_json=$(k -n exercise-24 get rs -o json)
jq -e --arg uid "$crit_uid" --arg rev "$crit_rev" '
  ([.items[] | select(any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid))]) as $rss |
  ($rss | length >= 2) and
  any($rss[]; (.metadata.annotations["deployment.kubernetes.io/revision"] == $rev) and
    .spec.template.spec.priorityClassName == "critical-priority") and
  any($rss[]; ((.spec.template.spec.priorityClassName // "") == ""))' <<< "$rs_json"
crit_rs_uid=$(jq -r --arg uid "$crit_uid" --arg rev "$crit_rev" '
  [.items[] | select(
    any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid) and
    .metadata.annotations["deployment.kubernetes.io/revision"] == $rev
  )][0].metadata.uid // empty' <<< "$rs_json")
[[ -n "$crit_rs_uid" ]]
pods_json=$(k -n exercise-24 get pods -o json)
jq -e --arg rsuid "$crit_rs_uid" '
  any(.items[];
    .metadata.deletionTimestamp == null and
    any(.metadata.ownerReferences[]?; .kind == "ReplicaSet" and .uid == $rsuid) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    .spec.priorityClassName == "critical-priority" and
    .spec.priority == 999999999)' <<< "$pods_json"
std_dep=$(k -n exercise-24 get deployment standard-app -o json)
jq -e '
  .spec.replicas == 1 and
  (.status.readyReplicas // 0) == 1 and
  any(.spec.template.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?busybox:1[.]36$"))' <<< "$std_dep"
std_uid=$(jq -r '.metadata.uid' <<< "$std_dep")
std_rs_uid=$(jq -r --arg uid "$std_uid" '
  [.items[] | select(
    any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid) and
    (.status.readyReplicas // 0) == 1
  )][0].metadata.uid // empty' <<< "$rs_json")
[[ -n "$std_rs_uid" ]]
jq -e --arg rsuid "$std_rs_uid" '
  any(.items[];
    .metadata.deletionTimestamp == null and
    any(.metadata.ownerReferences[]?; .kind == "ReplicaSet" and .uid == $rsuid) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    ((.spec.priority // 0) == 0))' <<< "$pods_json"
