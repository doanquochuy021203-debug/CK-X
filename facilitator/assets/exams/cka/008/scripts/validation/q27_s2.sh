#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c3 27

expected=$(k -n kube-system get cm kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' \
  | awk '/podSubnet:/ {print $2; exit}')
[[ -n "$expected" ]]

k -n tigera-operator get deployment tigera-operator -o json | jq -e '
  any(.status.conditions[]?; .type == "Available" and .status == "True") and
  (.status.readyReplicas // 0) >= 1' >/dev/null

k get installation.operator.tigera.io default -o json | jq -e --arg cidr "$expected" '
  any(.spec.calicoNetwork.ipPools[]?; .cidr == $cidr)' >/dev/null
