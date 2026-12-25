#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 06
dep_json=$(k -n exercise-06 get deployment webapp -o json)
dep_uid=$(jq -r '.metadata.uid' <<< "$dep_json")
dep_rev=$(jq -r '.metadata.annotations["deployment.kubernetes.io/revision"] // "0"' <<< "$dep_json")
[[ "$dep_rev" =~ ^[0-9]+$ ]] && (( dep_rev >= 3 ))
k -n exercise-06 get rs -o json | jq -e --arg uid "$dep_uid" --arg rev "$dep_rev" '
  def is_img($tag): test("^((docker[.]io/)?library/|docker[.]io/)?nginx:" + $tag + "$");
  ([.items[] | select(any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid))]) as $rss |
  ($rss | length >= 2) and
  any($rss[];
    (.metadata.annotations["deployment.kubernetes.io/revision"] == $rev) and
    (.status.readyReplicas // 0) == 3 and
    any(.spec.template.spec.containers[]; .image | is_img("1[.]28"))) and
  any($rss[];
    ((.status.replicas // 0) == 0) and
    any(.spec.template.spec.containers[]; .image | is_img("1[.]29")))'
