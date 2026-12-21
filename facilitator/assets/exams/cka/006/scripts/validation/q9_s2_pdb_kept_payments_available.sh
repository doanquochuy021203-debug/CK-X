#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=payments
node=cka-c1-worker2
stored=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q9 -o jsonpath='{.data.pdbUid}' 2>/dev/null) || exit 1
[ -n "$stored" ] || exit 1
# Same PDB object as created by setup, spec unchanged.
kubectl --context "$ctx" -n "$ns" get pdb payments-pdb -o json 2>/dev/null | jq -e --arg uid "$stored" '.metadata.uid == $uid
  and .spec.minAvailable == 2 and .spec.maxUnavailable == null
  and .spec.selector == {"matchLabels": {"app": "payments"}}' >/dev/null 2>&1 || exit 1
kubectl --context "$ctx" -n "$ns" get deployment payments >/dev/null 2>&1 || exit 1
# At least 2 Ready payments pods on nodes other than worker2 (bounded wait for pods that are still starting).
ready_elsewhere() {
  kubectl --context "$ctx" -n "$ns" get pods -l app=payments -o json 2>/dev/null | jq -r --arg n "$node" '.items[]
    | select(.metadata.deletionTimestamp == null and (.spec.nodeName // "") != "" and .spec.nodeName != $n)
    | select(any((.status.conditions // [])[]; .type == "Ready" and .status == "True"))
    | .metadata.name' | grep -c .
}
deadline=$((SECONDS + 60))
until [ "$(ready_elsewhere)" -ge 2 ]; do
  [ "$SECONDS" -lt "$deadline" ] || exit 1
  sleep 3
done
exit 0
