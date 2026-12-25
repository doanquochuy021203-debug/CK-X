#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n apps get deployment catalog -o json | jq -e --arg uid "$(cat /tmp/exam/.catalog-uid)" '
  .metadata.uid==$uid and .spec.strategy.type=="RollingUpdate" and .spec.replicas==2 and
  (.metadata.annotations["deployment.kubernetes.io/revision"]|tonumber)>1 and .status.updatedReplicas==2 and .status.readyReplicas==2' >/dev/null
k -n apps get pods -l app=catalog -o json | jq -e --rawfile old /tmp/exam/.catalog-pods '
  [.items[] | select(.metadata.deletionTimestamp==null)] | length==2 and all(.[];
    .metadata.uid as $uid | ($old|contains($uid)|not) and any(.status.conditions[]?; .type=="Ready" and .status=="True"))' >/dev/null
