#!/usr/bin/env bash
set -u
ctx=cka-c1
ns=logging-lab
# Cheap check first: the Deployment must have the native sidecar at all.
kubectl --context "$ctx" -n "$ns" get deployment ledger-app -o jsonpath='{range .spec.template.spec.initContainers[*]}{.name}={.restartPolicy}{"\n"}{end}' 2>/dev/null | grep -qx 'log-shipper=Always' || exit 1
ready_pod() {
  kubectl --context "$ctx" -n "$ns" get pods -l app=ledger-app -o json 2>/dev/null | jq -r '.items[]
    | select(.metadata.deletionTimestamp == null)
    | select(any((.spec.initContainers // [])[]; .name == "log-shipper" and .restartPolicy == "Always"))
    | select(any((.status.conditions // [])[]; .type == "Ready" and .status == "True"))
    | .metadata.name' 2>/dev/null | head -n1
}
pod=""
deadline=$((SECONDS + 60))
until pod=$(ready_pod) && [ -n "$pod" ]; do
  [ "$SECONDS" -lt "$deadline" ] || exit 1
  sleep 3
done
# The app writes one numbered line per second: the sidecar output must keep growing (live stream, not a one-off copy).
max_seq() {
  kubectl --context "$ctx" -n "$ns" logs "$pod" -c log-shipper --tail=20 2>/dev/null | sed -n 's/.* seq=\([0-9][0-9]*\) level=[A-Z]*.*/\1/p' | sort -n | tail -n1
}
first=$(max_seq)
[ -n "$first" ] || exit 1
for _ in 1 2 3; do
  sleep 4
  now=$(max_seq)
  [ -n "$now" ] && [ "$now" -gt "$first" ] && exit 0
done
exit 1
