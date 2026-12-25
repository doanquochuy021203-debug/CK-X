#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 23
[[ -s "$work/deploy-pending.json" ]]
pend_uid=$(jq -r '.metadata.uid // empty' "$work/deploy-pending.json")
pend_cpu=$(jq -r 'def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end; [.spec.template.spec.containers[0].resources.requests.cpu // "0" | cpu_m][0]' "$work/deploy-pending.json")
pend_mem=$(jq -r 'def mem_b: if endswith("Ki") then rtrimstr("Ki")|tonumber*1024 elif endswith("Mi") then rtrimstr("Mi")|tonumber*1048576 elif endswith("Gi") then rtrimstr("Gi")|tonumber*1073741824 elif endswith("Ti") then rtrimstr("Ti")|tonumber*1099511627776 elif endswith("K") or endswith("k") then .[:-1]|tonumber*1000 elif endswith("M") then rtrimstr("M")|tonumber*1000000 elif endswith("G") then rtrimstr("G")|tonumber*1000000000 else tonumber end; [.spec.template.spec.containers[0].resources.requests.memory // "0" | mem_b][0]' "$work/deploy-pending.json")
[[ -n "$pend_uid" ]]
k -n exercise-23 get resourcequota,limitrange -o json | jq -e '(.items | length) == 0'
dep_json=$(k -n exercise-23 get deployment web -o json)
jq -e --arg uid "$pend_uid" --argjson pcpu "$pend_cpu" --argjson pmem "$pend_mem" '
  def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end;
  def mem_b:
    if endswith("Ki") then rtrimstr("Ki")|tonumber*1024
    elif endswith("Mi") then rtrimstr("Mi")|tonumber*1048576
    elif endswith("Gi") then rtrimstr("Gi")|tonumber*1073741824
    elif endswith("Ti") then rtrimstr("Ti")|tonumber*1099511627776
    elif endswith("K") or endswith("k") then .[:-1]|tonumber*1000
    elif endswith("M") then rtrimstr("M")|tonumber*1000000
    elif endswith("G") then rtrimstr("G")|tonumber*1000000000
    else tonumber end;
  .metadata.uid == $uid and
  .spec.replicas == 3 and
  (.status.readyReplicas // 0) == 3 and
  (.status.availableReplicas // 0) == 3 and
  (.status.updatedReplicas // 0) == 3 and
  any(.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")) and
    ((.resources.requests.cpu // "0" | cpu_m) as $c | $c > 0 and $c < 500 and $c < $pcpu) and
    ((.resources.requests.memory // "0" | mem_b) as $m | $m > 0 and $m < 536870912 and $m <= $pmem))' <<< "$dep_json"
dep_rev=$(jq -r '.metadata.annotations["deployment.kubernetes.io/revision"] // empty' <<< "$dep_json")
rs_uid=$(k -n exercise-23 get rs -o json | jq -r --arg uid "$pend_uid" --arg rev "$dep_rev" '
  [.items[] | select(
    any(.metadata.ownerReferences[]?; .kind == "Deployment" and .uid == $uid) and
    .metadata.annotations["deployment.kubernetes.io/revision"] == $rev
  )][0].metadata.uid // empty')
[[ -n "$rs_uid" ]]
k -n exercise-23 get pods -o json | jq -e --arg rsuid "$rs_uid" '
  ([.items[] | select(
    .metadata.deletionTimestamp == null and
    any(.metadata.ownerReferences[]?; .kind == "ReplicaSet" and .uid == $rsuid) and
    any(.status.conditions[]?; .type == "Ready" and .status == "True") and
    (.spec.nodeName == "cka-c1-worker" or .spec.nodeName == "cka-c1-worker2")
  )] | length) == 3'
