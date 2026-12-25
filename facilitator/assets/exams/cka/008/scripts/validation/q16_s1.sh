#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 16

k get namespace exercise-16 >/dev/null

k -n exercise-16 get deployment load-app -o json | jq -e '
  def mc:
    if . == null then -1
    elif type == "number" then . * 1000
    elif endswith("m") then rtrimstr("m") | tonumber
    else tonumber * 1000
    end;
  .spec.replicas >= 1 and
  .spec.replicas <= 5 and
  (.status.readyReplicas // 0) >= 1 and
  any(.spec.template.spec.containers[];
    (.image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$")) and
    ((.resources.requests.cpu // null) | mc) == 50 and
    ((.resources.limits.cpu // null) | mc) == 100)' >/dev/null

k -n exercise-16 get service load-svc -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  any(.spec.ports[]; .port == 80 and (.protocol // "TCP") == "TCP")' >/dev/null

k -n exercise-16 get endpointslices -l kubernetes.io/service-name=load-svc -o json | jq -e '
  any(.items[].ports[]?; .port == 80 and (.protocol // "TCP") == "TCP") and
  ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | length) >= 1' >/dev/null
