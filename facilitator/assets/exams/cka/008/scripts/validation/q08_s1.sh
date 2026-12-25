#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 08
[[ -s $work/node-cordoned.json ]] || { echo "missing $work/node-cordoned.json" >&2; exit 1; }
[[ -s $work/pods-before-drain.json ]] || { echo "missing $work/pods-before-drain.json" >&2; exit 1; }
node_uid=$(k get node cka-c2-worker -o jsonpath='{.metadata.uid}')
[[ -n $node_uid ]] || { echo "could not read live cka-c2-worker UID" >&2; exit 1; }
jq -e --arg uid "$node_uid" '
  .kind == "Node" and
  .metadata.name == "cka-c2-worker" and
  .metadata.uid == $uid and
  .spec.unschedulable == true
' "$work/node-cordoned.json" >/dev/null || { echo "node-cordoned.json does not show cka-c2-worker cordoned with matching live UID" >&2; exit 1; }
rs_uids=$(k -n exercise-08 get replicasets -o json | jq -c --arg dep "drain-test" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind=="Deployment" and .name==$dep)) | .metadata.uid]')
[[ $rs_uids != "[]" ]] || { echo "live Deployment drain-test ReplicaSet not found in exercise-08" >&2; exit 1; }
jq -e --argjson rsuids "$rs_uids" '
  .kind == "List" and
  (.items | length == 3) and
  all(.items[];
    .metadata.namespace == "exercise-08" and
    any(.metadata.ownerReferences[]?; .kind=="ReplicaSet" and (.uid as $u | $rsuids | index($u) != null)) and
    any(.status.conditions[]?; .type=="Ready" and .status=="True") and
    (.spec.nodeName != null and .spec.nodeName != "" and .spec.nodeName != "cka-c2-worker") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))
  )
' "$work/pods-before-drain.json" >/dev/null || { echo "pods-before-drain.json does not capture 3 Ready drain-test Pods scheduled off cka-c2-worker" >&2; exit 1; }
