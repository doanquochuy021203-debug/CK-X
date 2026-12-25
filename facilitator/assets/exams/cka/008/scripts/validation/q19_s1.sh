#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 19

k get namespace exercise-19 >/dev/null

k -n exercise-19 get deployment web-app -o json | jq -e '
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2 and
  any(.spec.template.spec.containers[];
    .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$"))' >/dev/null

k -n exercise-19 get deployment api-app -o json | jq -e '
  .spec.replicas == 2 and
  (.status.readyReplicas // 0) == 2 and
  any(.spec.template.spec.containers[];
    .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]28$"))' >/dev/null

k -n exercise-19 get service web-service -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  any(.spec.ports[]; .port == 80 and (.protocol // "TCP") == "TCP")' >/dev/null

k -n exercise-19 get service api-service -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  any(.spec.ports[]; .port == 8080 and (.protocol // "TCP") == "TCP")' >/dev/null

k -n exercise-19 get endpointslices -l kubernetes.io/service-name=web-service -o json | jq -e '
  any(.items[].ports[]?; .port == 80 and (.protocol // "TCP") == "TCP") and
  ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | length) == 2' >/dev/null

k -n exercise-19 get endpointslices -l kubernetes.io/service-name=api-service -o json | jq -e '
  any(.items[].ports[]?; .port == 8080 and (.protocol // "TCP") == "TCP") and
  ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]?] | unique | length) == 2' >/dev/null

# Verify api-app actually listens on port 8080 (select a Ready, non-Terminating Pod).
api_sel=$(k -n exercise-19 get service api-service -o json | jq -r '.spec.selector | to_entries | map("\(.key)=\(.value)") | join(",")')
api_pod=$(k -n exercise-19 get pods -l "$api_sel" -o json | jq -er '
  [.items[] | select(
    (.metadata.deletionTimestamp // "") == "" and
    any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | .[0].metadata.name')
[[ -n "$api_pod" ]]
code=$(k -n exercise-19 exec "$api_pod" -- curl -sS --max-time 3 -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/)
[[ "$code" =~ ^[234][0-9][0-9]$ ]]
