#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
ds=$(k -n monitoring get ds monitoring-agent -o json)
jq -e '.status.numberReady==3 and .status.updatedNumberScheduled==3' <<<"$ds" >/dev/null
nodes=$(k get nodes -l kubernetes.io/os=linux -o json | jq -c '[.items[].metadata.name]|sort')
k -n monitoring get pods -l app=monitoring-agent -o json | jq -e --argjson nodes "$nodes" --arg uid "$(jq -r .metadata.uid <<<"$ds")" '
  [.items[] | select(.metadata.deletionTimestamp==null and .metadata.ownerReferences[0].uid==$uid and
    any(.status.conditions[]?; .type=="Ready" and .status=="True")) | .spec.nodeName] | sort==$nodes' >/dev/null
