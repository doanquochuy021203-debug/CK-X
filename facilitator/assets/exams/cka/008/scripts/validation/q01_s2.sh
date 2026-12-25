#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 01
k -n exercise-01 get pod web -o json | jq -e '
  def bytes: if endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576 else tonumber end;
  any(.spec.containers[].resources;
    .requests.cpu=="100m" and (.requests.memory|bytes)==67108864 and
    .limits.cpu=="250m" and (.limits.memory|bytes)==134217728)'
