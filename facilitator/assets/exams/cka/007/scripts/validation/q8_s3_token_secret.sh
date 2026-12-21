#!/usr/bin/env bash
set -u
# Secret deployer-token is a ServiceAccount token Secret for deployer with a token, and the kubeconfig uses exactly that token
# (no client certificate), server https://k8s-api-server:6443 and the cluster CA embedded.
ctx=cka-c1
ns=ci
kc=/home/candidate/exam/8/deployer.kubeconfig
json=$(kubectl --context "$ctx" -n "$ns" get secret deployer-token -o json 2>/dev/null) || { echo 'Secret ci/deployer-token missing' >&2; exit 1; }
printf '%s' "$json" | jq -e '.type == "kubernetes.io/service-account-token"
  and (.metadata.annotations["kubernetes.io/service-account.name"] // "") == "deployer"
  and ((.data.token // "") != "")' >/dev/null 2>&1 || { echo 'deployer-token is not a populated token Secret of deployer' >&2; exit 1; }
token=$(printf '%s' "$json" | jq -r '.data.token' | base64 -d 2>/dev/null) || exit 1
[ -n "$token" ] || exit 1
[ -s "$kc" ] || { echo "$kc missing" >&2; exit 1; }
view() { kubectl config --kubeconfig "$kc" view --raw --minify -o jsonpath="$1" 2>/dev/null; }
[ "$(view '{.clusters[0].cluster.server}')" = 'https://k8s-api-server:6443' ] || { echo 'wrong server' >&2; exit 1; }
[ "$(view '{.users[0].user.token}')" = "$token" ] || { echo 'kubeconfig token differs from the deployer-token Secret' >&2; exit 1; }
[ -z "$(view '{.users[0].user.client-certificate-data}')$(view '{.users[0].user.client-certificate}')$(view '{.users[0].user.client-key-data}')$(view '{.users[0].user.tokenFile}')" ] || { echo 'kubeconfig user is not token-only' >&2; exit 1; }
# CA embedded (data, not a path) and equal to the cluster CA.
[ -z "$(view '{.clusters[0].cluster.certificate-authority}')" ] || { echo 'CA referenced by path' >&2; exit 1; }
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
view '{.clusters[0].cluster.certificate-authority-data}' | base64 -d >"$tmp/kc-ca.crt" 2>/dev/null
[ -s "$tmp/kc-ca.crt" ] || { echo 'certificate-authority-data missing' >&2; exit 1; }
kubectl --context "$ctx" -n default get configmap kube-root-ca.crt -o jsonpath='{.data.ca\.crt}' >"$tmp/ca.crt" 2>/dev/null || exit 1
a=$(openssl x509 -in "$tmp/kc-ca.crt" -noout -fingerprint -sha256 2>/dev/null) || exit 1
b=$(openssl x509 -in "$tmp/ca.crt" -noout -fingerprint -sha256 2>/dev/null) || exit 1
[ -n "$a" ] && [ "$a" = "$b" ]
