#!/usr/bin/env bash
set -u
ckx-node cka-c2-worker systemctl disable --now kubelet
for attempt in $(seq 1 30); do
  ready=$(kubectl --context cka-c2 get node cka-c2-worker -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
  if [ "$ready" != "True" ]; then
    exit 0
  fi
  sleep 2
done
echo 'Timed out waiting for cka-c2-worker to become NotReady' >&2
exit 1
