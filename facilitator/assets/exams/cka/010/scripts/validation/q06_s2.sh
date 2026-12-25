#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
pods=$(k -n apps get pods -l app=catalog -o json | jq -er '
  [.items[] | select(.metadata.deletionTimestamp==null) | .spec as $s |
   select(any($s.volumes[]; .name as $volume | .configMap.name=="catalog-config" and
     any($s.containers[].volumeMounts[]?; .name==$volume and .mountPath=="/etc/catalog"))) | .metadata.name] | select(length==2) | .[]')
for pod in $pods; do
  [[ $(k -n apps logs "$pod") == version=2 ]]
  ready apps "$pod"
  [[ $(k -n apps exec "$pod" -- cat /etc/catalog/catalog.conf) == version=2 ]]
done
