#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n monitoring get ds monitoring-agent -o json | jq -e '.spec.template.spec |
  any(.tolerations[]?; .key=="node-role.kubernetes.io/control-plane" and .effect=="NoSchedule" and
    (.operator=="Exists" or (.operator=="Equal" and (.value//"")==""))) and
  .nodeSelector["kubernetes.io/os"]=="linux" and any(.containers[]; .name=="agent" and .image=="busybox:1.36")' >/dev/null
k get node cka-c1-control-plane -o json | jq -e 'any(.spec.taints[]?; .key=="node-role.kubernetes.io/control-plane" and .effect=="NoSchedule")' >/dev/null
