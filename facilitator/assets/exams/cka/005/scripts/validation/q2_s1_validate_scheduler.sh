#!/usr/bin/env bash
set -u
for _ in $(seq 1 60); do
  ready=$(kubectl --context cka-c2 -n kube-system get pod -l component=kube-scheduler -o jsonpath='{.items[0].status.containerStatuses[0].ready}' 2>/dev/null || true)
  if [ "$ready" = true ]; then exit 0; fi
  sleep 2
done
echo 'kube-scheduler did not become Running and Ready' >&2
exit 1
