#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
k -n default get pod storage-check -o json | jq -e '.spec as $s |
  any($s.volumes[]; .name as $volume | .persistentVolumeClaim.claimName=="fast-ssd-claim" and
  any($s.containers[0].volumeMounts[]?; .name==$volume and .mountPath=="/data" and .readOnly!=true)) and
  $s.containers[0].image=="nginx:1.28"' >/dev/null
ready default storage-check
k -n default exec storage-check -- sh -ec '
  grep -q " /data " /proc/mounts
  file=$(mktemp /data/.ckx.XXXXXX)
  echo ckx-test > "$file"
  grep -qx ckx-test "$file"
  rm -f "$file"'
