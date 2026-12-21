#!/usr/bin/env bash
set -u
# The marker state only counts when etcd serves the restored data directory (the untouched cluster has the same markers).
ckx-node cka-c2-control-plane grep -q -- '--data-dir=/var/lib/etcd-restore' /etc/kubernetes/manifests/etcd.yaml 2>/dev/null || { echo 'etcd manifest does not use /var/lib/etcd-restore' >&2; exit 1; }
for _ in $(seq 1 60); do
  before=$(kubectl --context cka-c2 -n etcd-restore get configmap before-snapshot -o jsonpath='{.data.marker}' 2>/dev/null || true)
  after=$(kubectl --context cka-c2 -n etcd-restore get configmap after-snapshot -o name 2>/dev/null || true)
  if [ "$before" = before ] && [ -z "$after" ]; then exit 0; fi
  sleep 2
done
echo 'restored marker state was not observed' >&2
exit 1
