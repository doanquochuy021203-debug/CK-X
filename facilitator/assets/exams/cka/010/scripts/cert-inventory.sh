#!/bin/bash
# Run through ckx-node. Record only public serials and expiration dates.
set -euo pipefail
cd /etc/kubernetes
record() {
  local result
  result=$(openssl x509 -noout -serial -enddate | paste -sd ' ')
  printf '%s %s\n' "$1" "$result"
}
for cert in apiserver apiserver-etcd-client apiserver-kubelet-client front-proxy-client \
            etcd/healthcheck-client etcd/peer etcd/server; do
  record "$cert" < "pki/$cert.crt"
done
for config in admin.conf controller-manager.conf scheduler.conf super-admin.conf; do
  if [[ $config == super-admin.conf && ! -f $config ]]; then continue; fi
  awk '$1=="client-certificate-data:" {print $2}' "$config" | base64 -d | record "$config"
done
