#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 14
k -n exercise-14 get deployment app -o json | jq -e '
  .spec.replicas == 3 and
  (.status.readyReplicas // 0) == 3 and
  (.status.availableReplicas // 0) == 3 and
  .metadata.labels.env == "staging" and
  .spec.template.metadata.labels.env == "staging" and
  any(.spec.template.spec.containers[]; .image | test("^((docker[.]io/)?library/|docker[.]io/)?nginx:1[.]27$"))'
k -n exercise-14 get pods -l env=staging -o json | jq -e '
  ([.items[] | select(.metadata.deletionTimestamp == null and any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length) == 3'
k -n exercise-14 get svc app-svc -o json | jq -e '
  (.spec.type // "ClusterIP") == "ClusterIP" and
  .metadata.labels.env == "staging" and
  any(.spec.ports[]?; .port == 80 and (.targetPort == 80 or .targetPort == null))'
k -n exercise-14 get endpointslices -l kubernetes.io/service-name=app-svc -o json | jq -e '
  ([.items[].endpoints[]? | select(.conditions.ready == true) | .addresses[]] | unique | length) == 3 and
  any(.items[].ports[]?; .port == 80)'
