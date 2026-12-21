#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
ckx-node "$node" sh -c 'mkdir -p /etc/kubernetes/.ckx-orig /opt/backup; if [ ! -f /etc/kubernetes/.ckx-orig/etcd.yaml ]; then cp /etc/kubernetes/manifests/etcd.yaml /etc/kubernetes/.ckx-orig/etcd.yaml; fi; cp /etc/kubernetes/.ckx-orig/etcd.yaml /etc/kubernetes/manifests/etcd.yaml; rm -rf /opt/backup/etcd-snapshot.db /var/lib/etcd-restore' || exit 1
kubectl --context cka-c2 create namespace etcd-restore --dry-run=client -o yaml | kubectl --context cka-c2 apply -f - || exit 1
kubectl --context cka-c2 -n etcd-restore delete configmap after-snapshot --ignore-not-found || exit 1
kubectl --context cka-c2 -n etcd-restore create configmap before-snapshot --from-literal=marker=before --dry-run=client -o yaml | kubectl --context cka-c2 apply -f -
