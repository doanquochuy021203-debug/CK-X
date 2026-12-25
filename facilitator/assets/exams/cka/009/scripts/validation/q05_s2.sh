#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n data get deployment db-app -o json | check '.spec.replicas==2 and (.spec.template.spec as $s |
  any($s.volumes[]?; .persistentVolumeClaim.claimName=="db-storage" and (.name as $v |
    any($s.containers[]; .name=="app" and any(.volumeMounts[]?; .name==$v and .mountPath=="/data")))))'
k -n data rollout status deployment/db-app --timeout=45s
pods=$(k -n data get pods -l app=db-app -o json | jq -r '.items[] | select(.metadata.deletionTimestamp==null and any(.status.conditions[]?; .type=="Ready" and .status=="True")) | .metadata.name')
mapfile -t names <<< "$pods"
[[ ${#names[@]} == 2 ]]
file=/data/.ckx-$$-$RANDOM
for i in 0 1; do
  k -n data exec "${names[i]}" -c app -- sh -c 'echo "$1" > "$2"' sh "$i" "$file"
  [[ $(k -n data exec "${names[1-i]}" -c app -- cat "$file") == "$i" ]]
done
k -n data exec "${names[0]}" -c app -- rm -f "$file"
