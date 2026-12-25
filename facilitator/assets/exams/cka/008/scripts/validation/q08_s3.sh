#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 08
[[ -s $work/pods-after-scale.json ]] || { echo "missing $work/pods-after-scale.json" >&2; exit 1; }
k -n exercise-08 get deployment drain-test -o json | jq -e '
  .spec.replicas == 6 and
  any(.spec.template.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))
' >/dev/null || { echo "Deployment exercise-08/drain-test does not have spec.replicas=6 and image nginx:1.27" >&2; exit 1; }
rs_uids=$(k -n exercise-08 get replicasets -o json | jq -c --arg dep "drain-test" '[.items[] | select(any(.metadata.ownerReferences[]?; .kind=="Deployment" and .name==$dep)) | .metadata.uid]')
[[ $rs_uids != "[]" ]] || { echo "live Deployment drain-test ReplicaSet not found in exercise-08" >&2; exit 1; }
jq -e --argjson rsuids "$rs_uids" '
  .kind == "List" and
  (.items | length == 6) and
  all(.items[];
    .metadata.namespace == "exercise-08" and
    any(.metadata.ownerReferences[]?; .kind=="ReplicaSet" and (.uid as $u | $rsuids | index($u) != null)) and
    any(.status.conditions[]?; .type=="Ready" and .status=="True") and
    any(.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))
  ) and
  any(.items[]; .spec.nodeName == "cka-c2-worker")
' "$work/pods-after-scale.json" >/dev/null || { echo "pods-after-scale.json does not show 6 Ready drain-test Pods including cka-c2-worker" >&2; exit 1; }
deadline=$((SECONDS + 60))
until k -n exercise-08 get deployment drain-test -o json | jq -e '
  .status.readyReplicas == 6 and
  any(.status.conditions[]?; .type=="Available" and .status=="True")
' >/dev/null; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "Deployment exercise-08/drain-test is not Available with 6 ready replicas" >&2
    exit 1
  fi
  sleep 3
done
