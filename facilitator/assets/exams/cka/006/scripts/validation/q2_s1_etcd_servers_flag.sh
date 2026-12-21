#!/usr/bin/env bash
set -u
# The kube-apiserver manifest must use the etcd client port 2379 again (a single etcd server).
flags=$(ckx-node cka-c3-control-plane cat /etc/kubernetes/manifests/kube-apiserver.yaml 2>/dev/null | grep -o -- '--etcd-servers=[^ "]*' | tr -d '\r')
[ "$(printf '%s\n' "$flags" | grep -c .)" = 1 ] || { echo "expected exactly one --etcd-servers flag, got: $flags" >&2; exit 1; }
[ "$flags" = --etcd-servers=https://127.0.0.1:2379 ] || { echo "kube-apiserver uses $flags" >&2; exit 1; }
