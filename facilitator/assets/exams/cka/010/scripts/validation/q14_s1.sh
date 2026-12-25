#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c1
claim=$(k -n default get pvc fast-ssd-claim -o json)
pv=$(jq -er 'select(.spec.storageClassName=="fast-ssd" and .spec.accessModes==["ReadWriteOnce"] and
  .spec.resources.requests.storage=="20Gi" and .status.phase=="Bound") | .spec.volumeName' <<<"$claim")
k get storageclass fast-ssd -o json | jq -e '.provisioner=="rancher.io/local-path" and .volumeBindingMode=="WaitForFirstConsumer"' >/dev/null
k get pv "$pv" -o json | jq -e --arg uid "$(jq -r .metadata.uid <<<"$claim")" '
  .spec.claimRef.uid==$uid and .spec.storageClassName=="fast-ssd" and .spec.capacity.storage=="20Gi" and
  .metadata.annotations["pv.kubernetes.io/provisioned-by"]=="rancher.io/local-path" and .status.phase=="Bound"' >/dev/null
