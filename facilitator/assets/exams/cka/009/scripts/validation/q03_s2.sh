#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
for kind in pods deployments.apps; do
  k auth can-i list "$kind" -n staging --as=dev-user --quiet
  for verb in get create watch update delete; do
    [[ $(k auth can-i "$verb" "$kind" -n staging --as=dev-user) == no ]]
  done
  [[ $(k auth can-i list "$kind" -n default --as=dev-user) == no ]]
  [[ $(k auth can-i list "$kind" --all-namespaces --as=dev-user) == no ]]
done
[[ $(k auth can-i list secrets -n staging --as=dev-user) == no ]]
