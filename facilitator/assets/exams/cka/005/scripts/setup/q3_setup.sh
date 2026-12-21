#!/usr/bin/env bash
set -u
node=cka-c2-control-plane
kubectl --context cka-c2 -n controller-repair delete deployment,replicaset,pod -l app=web-ctl --ignore-not-found=true --wait=false >/dev/null 2>&1 || true
ckx-node "$node" sh -c 'mkdir -p /etc/kubernetes/.ckx-orig; if [ ! -f /etc/kubernetes/.ckx-orig/kube-controller-manager.yaml ]; then cp /etc/kubernetes/manifests/kube-controller-manager.yaml /etc/kubernetes/.ckx-orig/kube-controller-manager.yaml; fi; cp /etc/kubernetes/.ckx-orig/kube-controller-manager.yaml /etc/kubernetes/manifests/kube-controller-manager.yaml' || exit 1
ckx-node "$node" sh -c 'sed -i "s#--root-ca-file=/etc/kubernetes/pki/ca.crt#--root-ca-file=/etc/kubernetes/pki/ckx-missing-ca.crt#" /etc/kubernetes/manifests/kube-controller-manager.yaml && grep -q ckx-missing-ca.crt /etc/kubernetes/manifests/kube-controller-manager.yaml' || exit 1
kubectl --context cka-c2 create namespace controller-repair --dry-run=client -o yaml | kubectl --context cka-c2 apply -f - || exit 1
kubectl --context cka-c2 -n controller-repair create deployment web-ctl --image=nginx:1.27 --replicas=3 --dry-run=client -o yaml | kubectl --context cka-c2 apply -f -
