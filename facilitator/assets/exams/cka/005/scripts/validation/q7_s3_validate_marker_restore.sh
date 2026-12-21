#!/usr/bin/env bash
set -u
for _ in $(seq 1 60); do
  before=$(kubectl --context cka-c2 -n etcd-restore get configmap before-snapshot -o jsonpath='{.data.marker}' 2>/dev/null || true)
  after=$(kubectl --context cka-c2 -n etcd-restore get configmap after-snapshot -o name 2>/dev/null || true)
  if [ "$before" = before ] && [ -z "$after" ]; then exit 0; fi
  sleep 2
done
echo 'restored marker state was not observed' >&2
exit 1
