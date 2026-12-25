#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 05
k -n exercise-05 get netpol backend-policy -o json | jq -e '
  def match_kv($k; $v):
    (.matchLabels == {($k): $v} and ((.matchExpressions // []) | length == 0)) or
    (((.matchLabels // {}) | length == 0) and (.matchExpressions | length == 1) and
      (.matchExpressions[0] | .key == $k and .operator == "In" and .values == [$v]));
  (.spec.podSelector | match_kv("role"; "backend")) and
  ((.spec.policyTypes // []) | index("Ingress") != null and index("Egress") != null) and
  ((.spec.ingress // []) | length > 0) and
  (all(.spec.ingress[];
    ((.from // []) | length > 0) and
    (all(.from[]; ((has("namespaceSelector") | not) or (.namespaceSelector | match_kv("kubernetes.io/metadata.name"; "exercise-05"))) and (has("ipBlock") | not) and has("podSelector") and (.podSelector | match_kv("role"; "frontend")))) and
    ((.ports // []) | length > 0) and
    (all(.ports[]; (.port == 80) and ((.endPort == null) or (.endPort == 80)) and ((.protocol // "TCP") == "TCP"))))) and
  ((.spec.egress // []) | length > 0) and
  (all(.spec.egress[];
    ((.to // []) | length > 0) and
    (all(.to[]; (has("ipBlock") | not) and has("namespaceSelector") and has("podSelector") and
      (.namespaceSelector | match_kv("kubernetes.io/metadata.name"; "kube-system")) and
      (.podSelector | match_kv("k8s-app"; "kube-dns")))) and
    ((.ports // []) | length > 0) and
    (all(.ports[]; .port == 53 and ((.endPort == null) or (.endPort == 53)) and (((.protocol // "TCP") == "UDP") or ((.protocol // "TCP") == "TCP")))))) and
  any(.spec.egress[].ports[]; .port == 53 and ((.endPort == null) or (.endPort == 53)) and (.protocol // "TCP") == "UDP") and
  any(.spec.egress[].ports[]; .port == 53 and ((.endPort == null) or (.endPort == 53)) and (.protocol // "TCP") == "TCP")'
