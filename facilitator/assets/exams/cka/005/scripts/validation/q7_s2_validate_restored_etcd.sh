#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
check_manifest() {
  manifest=$(ckx-node "$node" cat /etc/kubernetes/manifests/etcd.yaml 2>/dev/null || true)
  data_dir=$(printf '%s\n' "$manifest" | grep -o -- '--data-dir=[^ ]*' | head -n 1)
  [ "$data_dir" = --data-dir=/var/lib/etcd-restore ] \
    && printf '%s\n' "$manifest" | grep -Eq 'path: /var/lib/etcd-restore[[:space:]]*$' \
    && printf '%s\n' "$manifest" | grep -Eq 'mountPath: /var/lib/etcd-restore[[:space:]]*$'
}
# Fail fast: etcd must be configured to serve the restored directory, and that directory must exist.
check_manifest || { echo 'etcd manifest does not use /var/lib/etcd-restore for --data-dir, hostPath and mountPath' >&2; exit 1; }
ckx-node "$node" test -d /var/lib/etcd-restore/member || { echo '/var/lib/etcd-restore/member does not exist on the node' >&2; exit 1; }
for _ in $(seq 1 60); do
  ready=$(kubectl --context cka-c2 -n kube-system get pod -l component=etcd -o jsonpath='{.items[0].status.containerStatuses[0].ready}' 2>/dev/null || true)
  if [ "$ready" = true ] && check_manifest; then
    exit 0
  fi
  sleep 2
done
echo 'etcd is not running from the restored data directory' >&2
exit 1
