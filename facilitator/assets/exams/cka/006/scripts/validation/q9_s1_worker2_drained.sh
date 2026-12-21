#!/usr/bin/env bash
set -u
ctx=cka-c1
node=cka-c1-worker2
[ "$(kubectl --context "$ctx" get node "$node" -o jsonpath='{.spec.unschedulable}' 2>/dev/null)" = true ] || exit 1
# No pod left on worker2 except DaemonSet pods (and finished pods).
left=$(kubectl --context "$ctx" get pods -A --field-selector spec.nodeName="$node" -o json 2>/dev/null | jq -r '.items[]
  | select(.status.phase != "Succeeded" and .status.phase != "Failed")
  | select(all((.metadata.ownerReferences // [])[]; .kind != "DaemonSet"))
  | "\(.metadata.namespace)/\(.metadata.name)"') || exit 1
[ -z "$left" ]
