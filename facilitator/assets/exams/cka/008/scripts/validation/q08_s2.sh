#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2 08
[[ -s $work/pods-after-drain.json ]] || { echo "missing $work/pods-after-drain.json" >&2; exit 1; }
ds_uids=$(k get daemonsets -A -o json | jq -c '[.items[].metadata.uid]')
[[ $ds_uids != "[]" ]] || { echo "could not read live DaemonSet UIDs" >&2; exit 1; }
jq -e --argjson dsuids "$ds_uids" '
  .kind == "List" and
  (.items | type == "array") and
  (.items | length >= 1) and
  all(.items[];
    .spec.nodeName == "cka-c2-worker" and
    any(.metadata.ownerReferences[]?; .kind=="DaemonSet" and (.uid as $du | $dsuids | index($du) != null))
  )
' "$work/pods-after-drain.json" >/dev/null || { echo "pods-after-drain.json does not show only live DaemonSet Pods on cka-c2-worker" >&2; exit 1; }
node_json=$(k get node cka-c2-worker -o json)
echo "$node_json" | jq -e '
  (.spec.unschedulable != true) and
  any(.status.conditions[]?; .type=="Ready" and .status=="True")
' >/dev/null || { echo "cka-c2-worker is still cordoned or not Ready" >&2; exit 1; }
