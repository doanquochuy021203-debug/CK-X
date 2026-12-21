#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=payments
node=cka-c1-worker2
# currentHealthy >= 2 is also true before the drain, so it only counts once worker2 is cordoned, holds no
# payments pod, and the PDB is still the original object.
[ "$(kubectl --context "$ctx" get node "$node" -o jsonpath='{.spec.unschedulable}' 2>/dev/null)" = true ] || exit 1
on2=$(kubectl --context "$ctx" -n "$ns" get pods -l app=payments --field-selector spec.nodeName="$node" -o name 2>/dev/null) || exit 1
[ -z "$on2" ] || exit 1
stored=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q9 -o jsonpath='{.data.pdbUid}' 2>/dev/null) || exit 1
[ -n "$stored" ] || exit 1
pdb_ok() {
  kubectl --context "$ctx" -n "$ns" get pdb payments-pdb -o json 2>/dev/null | jq -e --arg uid "$stored" '.metadata.uid == $uid
    and .spec.minAvailable == 2
    and (.status.observedGeneration // 0) == .metadata.generation
    and (.status.currentHealthy // 0) >= 2' >/dev/null 2>&1
}
deadline=$((SECONDS + 30))
until pdb_ok; do
  [ "$SECONDS" -lt "$deadline" ] || exit 1
  sleep 3
done
exit 0
