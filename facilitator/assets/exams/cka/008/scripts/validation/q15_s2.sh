#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 15

k -n exercise-15 get gateway web-gateway -o json | jq -e '
  .spec.gatewayClassName == "envoy" and
  any(.spec.listeners[]?;
    .port == 80 and
    .protocol == "HTTP" and
    ((.allowedRoutes.namespaces.from // "Same") | . == "Same" or . == "All")) and
  any(.status.conditions[]?; .type == "Accepted" and .status == "True") and
  any(.status.conditions[]?; .type == "Programmed" and .status == "True") and
  ((.status.addresses[0].value // "") | length > 0)' >/dev/null
