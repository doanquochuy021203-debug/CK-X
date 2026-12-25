#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 23
[[ -s "$work/deploy-pending.json" && -s "$work/pods-pending.json" ]]
live_dep_uid=$(k -n exercise-23 get deployment web -o jsonpath='{.metadata.uid}')
[[ -n "$live_dep_uid" ]]
k -n exercise-23 get resourcequota,limitrange -o json | jq -e '(.items | length) == 0'
jq -e --arg uid "$live_dep_uid" '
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
  .kind == "Deployment" and
  .metadata.name == "web" and
  .metadata.namespace == "exercise-23" and
  .metadata.uid == $uid and
  .spec.replicas == 3 and
  any(.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")) and
    ((.resources.requests.cpu // "0" | cpu_m) >= 500) and
    ((.resources.requests.memory // "0" | mem_b) >= 536870912))' "$work/deploy-pending.json"
pend_cpu=$(jq -r 'def cpu_m: if type=="number" then .*1000 elif endswith("m") then rtrimstr("m")|tonumber else tonumber*1000 end; [.spec.template.spec.containers[0].resources.requests.cpu // "0" | cpu_m][0]' "$work/deploy-pending.json")
pend_mem=$(jq -r 'def mem_b: if endswith("Ki") then rtrimstr("Ki")|tonumber*1024 elif endswith("Mi") then rtrimstr("Mi")|tonumber*1048576 elif endswith("Gi") then rtrimstr("Gi")|tonumber*1073741824 elif endswith("Ti") then rtrimstr("Ti")|tonumber*1099511627776 elif endswith("K") or endswith("k") then .[:-1]|tonumber*1000 elif endswith("M") then rtrimstr("M")|tonumber*1000000 elif endswith("G") then rtrimstr("G")|tonumber*1000000000 else tonumber end; [.spec.template.spec.containers[0].resources.requests.memory // "0" | mem_b][0]' "$work/deploy-pending.json")
sel_json=$(jq -c '.spec.selector.matchLabels // {}' "$work/deploy-pending.json")
jq -e --argjson sel "$sel_json" --argjson pcpu "$pend_cpu" --argjson pmem "$pend_mem" '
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
  def matches_sel($lbls): ($sel | length > 0) and (($sel | to_entries) | all(.[]; $lbls[.key] == .value));
  any(.items[];
    .metadata.namespace == "exercise-23" and
    matches_sel(.metadata.labels // {}) and
    .status.phase == "Pending" and
    any(.spec.containers[];
      ((.resources.requests.cpu // "0" | cpu_m) == $pcpu) and
      ((.resources.requests.memory // "0" | mem_b) == $pmem)) and
    any(.status.conditions[]?;
      .type == "PodScheduled" and .status == "False" and
      (.reason == "Unschedulable") and
      ((.message // "") | test("Insufficient (cpu|memory)"; "i"))))' "$work/pods-pending.json"
