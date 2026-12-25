#!/bin/bash
source /tmp/exam-assets/scripts/lib.sh cka-c5 11
worker=cka-c5-worker
k_active=$(ckx-node "$worker" systemctl is-active kubelet 2>/dev/null | tr -d '\r' | tail -n 1 || true)
[ "$k_active" = "active" ] || { echo "kubelet on $worker is '${k_active:-inactive}', not active" >&2; exit 1; }
deadline=$((SECONDS + 60))
until [ "$(k get node "$worker" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)" = "True" ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    echo "node $worker is not Ready" >&2
    exit 1
  fi
  sleep 3
done
