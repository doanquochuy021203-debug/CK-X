#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 12
[[ -s "$work/pvc-bound.json" ]]
k get namespace exercise-12 >/dev/null
k get pv my-pv -o json | jq -e '
  def bytes:
    if endswith("Ki") then rtrimstr("Ki") | tonumber * 1024
    elif endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576
    elif endswith("Gi") then rtrimstr("Gi") | tonumber * 1073741824
    elif endswith("Ti") then rtrimstr("Ti") | tonumber * 1099511627776
    elif endswith("K") or endswith("k") then .[:-1] | tonumber * 1000
    elif endswith("M") then rtrimstr("M") | tonumber * 1000000
    elif endswith("G") then rtrimstr("G") | tonumber * 1000000000
    else tonumber end;
  (.spec.capacity.storage | bytes) == 1073741824 and
  .spec.accessModes == ["ReadWriteOnce"] and
  .spec.storageClassName == "manual" and
  .spec.persistentVolumeReclaimPolicy == "Retain" and
  ((.spec.hostPath.path // "") | rtrimstr("/")) == "/data/exercise-12"'
jq -e '
  def bytes:
    if endswith("Ki") then rtrimstr("Ki") | tonumber * 1024
    elif endswith("Mi") then rtrimstr("Mi") | tonumber * 1048576
    elif endswith("Gi") then rtrimstr("Gi") | tonumber * 1073741824
    elif endswith("Ti") then rtrimstr("Ti") | tonumber * 1099511627776
    elif endswith("K") or endswith("k") then .[:-1] | tonumber * 1000
    elif endswith("M") then rtrimstr("M") | tonumber * 1000000
    elif endswith("G") then rtrimstr("G") | tonumber * 1000000000
    else tonumber end;
  .kind == "PersistentVolumeClaim" and
  .metadata.name == "my-pvc" and
  .metadata.namespace == "exercise-12" and
  .spec.storageClassName == "manual" and
  .spec.accessModes == ["ReadWriteOnce"] and
  (.spec.resources.requests.storage | bytes) == 524288000 and
  .spec.volumeName == "my-pv" and
  .status.phase == "Bound"' "$work/pvc-bound.json"
