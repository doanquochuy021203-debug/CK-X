#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1 25
k get namespace exercise-25 >/dev/null
k get storageclass local-storage -o json | jq -e '
  .provisioner == "kubernetes.io/no-provisioner" and
  .volumeBindingMode == "WaitForFirstConsumer"'
k get pv local-pv-1 -o json | jq -e '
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
  .spec.storageClassName == "local-storage" and
  ((.spec.local.path // "") | rtrimstr("/")) == "/tmp/k8s-pv" and
  any(.spec.nodeAffinity.required.nodeSelectorTerms[]?;
    any(.matchExpressions[]?;
      .key == "kubernetes.io/hostname" and
      .operator == "In" and
      .values == ["cka-c1-worker2"]))'
