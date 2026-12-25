#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c2
uid=$(k -n maintenance get rs reports -o jsonpath='{.metadata.uid}')
k -n maintenance get pods -l app=reports -o json | check --arg uid "$uid" '
  (.items|length)==2 and all(.items[]; .spec.nodeName!=null and .spec.nodeName!="cka-c2-worker2" and
    any(.metadata.ownerReferences[]?; .uid==$uid) and any(.status.conditions[]?; .type=="Ready" and .status=="True"))'
[[ -s /tmp/exam/.database-id ]]
k -n maintenance get pod database -o json | check --arg id "$(cat /tmp/exam/.database-id)" '
  .spec.nodeName=="cka-c2-worker2" and .metadata.deletionTimestamp==null and
  .status.containerStatuses[0].containerID==$id and .status.containerStatuses[0].ready'
[[ $(k -n maintenance exec database -- redis-cli get inventory) == 217 ]]
k -n maintenance exec database -- test -s /data/dump.rdb
