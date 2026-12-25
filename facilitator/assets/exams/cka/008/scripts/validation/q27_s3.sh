#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c3 27

k get nodes -o json | jq -e '
  (.items | length) >= 2 and
  all(.items[]; any(.status.conditions[]?; .type == "Ready" and .status == "True"))' >/dev/null

k -n calico-system get daemonset calico-node -o json | jq -e '
  (.status.desiredNumberScheduled // 0) >= 2 and
  .status.numberReady == .status.desiredNumberScheduled' >/dev/null

k -n calico-system get deployment calico-kube-controllers -o json | jq -e '
  any(.status.conditions[]?; .type == "Available" and .status == "True") and
  (.status.readyReplicas // 0) >= 1' >/dev/null

k -n kube-system get deployment coredns -o json | jq -e '
  any(.status.conditions[]?; .type == "Available" and .status == "True") and
  (.status.readyReplicas // 0) >= 1' >/dev/null
