#!/usr/bin/env bash
set -u
ctx=cka-c3
node=cka-c3-worker
ready() { kubectl --context "$ctx" --request-timeout=10s get node "$node" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true; }
# Fail fast: the node must be Ready now, then stay Ready for 30 s.
[ "$(ready)" = True ] || { echo "$node is not Ready" >&2; exit 1; }
for _ in $(seq 1 6); do
  sleep 5
  [ "$(ready)" = True ] || { echo "$node lost Ready" >&2; exit 1; }
done
# The kubelet must really be running (a stale Ready status would not survive the 30 s, but check anyway).
[ "$(ckx-node "$node" systemctl is-active kubelet 2>/dev/null | tr -d '\r')" = active ] || { echo 'kubelet is not active' >&2; exit 1; }
exit 0
