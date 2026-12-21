#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
for _ in $(seq 1 60); do
  ready=$(kubectl --context cka-c2 -n kube-system get pod -l component=etcd -o jsonpath='{.items[0].status.containerStatuses[0].ready}' 2>/dev/null || true)
  manifest=$(ckx-node "$node" cat /etc/kubernetes/manifests/etcd.yaml 2>/dev/null || true)
  data_dir=$(printf '%s\n' "$manifest" | grep -o -- '--data-dir=[^ ]*' | head -n 1)
  if [ "$ready" = true ] && [ "$data_dir" = --data-dir=/var/lib/etcd-restore ] \
    && printf '%s\n' "$manifest" | grep -Eq 'path: /var/lib/etcd-restore[[:space:]]*$' \
    && printf '%s\n' "$manifest" | grep -Eq 'mountPath: /var/lib/etcd-restore[[:space:]]*$'; then
    exit 0
  fi
  sleep 2
done
echo 'etcd is not running from the restored data directory' >&2
exit 1
