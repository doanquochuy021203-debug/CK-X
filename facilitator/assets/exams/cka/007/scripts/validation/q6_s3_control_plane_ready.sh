#!/usr/bin/env bash
set -u
ctx=cka-c2
cp=cka-c2-control-plane
# Paired positive check: the control plane node was really upgraded (a fresh node is Ready and schedulable too).
[ "$(kubectl --context "$ctx" get node "$cp" -o jsonpath='{.status.nodeInfo.kubeletVersion}' 2>/dev/null)" = v1.37.0 ] \
  || { echo "kubelet of $cp is not v1.37.0" >&2; exit 1; }
[ "$(kubectl --context "$ctx" get node "$cp" -o jsonpath='{.spec.unschedulable}' 2>/dev/null)" != true ] \
  || { echo "$cp is still cordoned" >&2; exit 1; }
deadline=$((SECONDS + 60))
until [ "$(kubectl --context "$ctx" get node "$cp" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" = True ]; do
  [ "$SECONDS" -lt "$deadline" ] || { echo "$cp is not Ready" >&2; exit 1; }
  sleep 5
done
exit 0
