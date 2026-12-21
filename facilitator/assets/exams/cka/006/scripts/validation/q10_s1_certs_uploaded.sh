#!/usr/bin/env bash
set -u
ctx=cka-c2
ref=$(kubectl --context "$ctx" -n kube-system get configmap ckx-q10 -o jsonpath='{.metadata.creationTimestamp}' 2>/dev/null)
[ -n "$ref" ] || { echo 'setup record kube-system/ckx-q10 is missing' >&2; exit 1; }
secret=$(kubectl --context "$ctx" -n kube-system get secret kubeadm-certs -o json 2>/dev/null) || { echo 'Secret kube-system/kubeadm-certs not found' >&2; exit 1; }
created=$(jq -r '.metadata.creationTimestamp' <<<"$secret")
[ "$(jq -r '.data | has("ca.crt") and has("ca.key") and has("sa.key")' <<<"$secret")" = true ] || { echo 'kubeadm-certs does not contain the control plane certificates' >&2; exit 1; }
c=$(date -d "$created" +%s 2>/dev/null) || exit 1
r=$(date -d "$ref" +%s 2>/dev/null) || exit 1
[ "$c" -ge "$r" ] || { echo 'kubeadm-certs was not uploaded after setup' >&2; exit 1; }
