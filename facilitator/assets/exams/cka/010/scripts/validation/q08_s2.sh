#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n legacy get service legacy-app >/dev/null
workers=$(k get nodes -l '!node-role.kubernetes.io/control-plane' -o json | jq -er '
  [.items[].status.addresses[] | select(.type=="InternalIP") | .address+":30080"] | select(length==2) | .[]')
for host in legacy-app:3000 $workers; do
  [[ $(k -n legacy exec nodeport-check -- wget -qO- -T 5 "http://$host/") == 'legacy service ok' ]]
done
