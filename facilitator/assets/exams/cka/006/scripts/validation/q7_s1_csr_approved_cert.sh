#!/usr/bin/env bash
set -u
ctx=cka-c1
dir=/home/candidate/exam/7
crt=$dir/anna.crt
[ -s "$crt" ] || exit 1
openssl x509 -in "$crt" -noout 2>/dev/null || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
# Issued by the cluster CA (the kube-apiserver-client signer uses it), for CN=anna O=dev, client auth, the key anna.key.
kubectl --context "$ctx" -n default get configmap kube-root-ca.crt -o jsonpath='{.data.ca\.crt}' >"$tmp/ca.crt" 2>/dev/null || exit 1
openssl verify -CAfile "$tmp/ca.crt" "$crt" >/dev/null 2>&1 || exit 1
subj=$(openssl x509 -in "$crt" -noout -subject -nameopt RFC2253 2>/dev/null) || exit 1
printf '%s' "$subj" | grep -Eq '(^|[=,])CN=anna(,|$)' || exit 1
printf '%s' "$subj" | grep -Eq '(^|[=,])O=dev(,|$)' || exit 1
openssl x509 -in "$crt" -noout -ext extendedKeyUsage 2>/dev/null | grep -q 'TLS Web Client Authentication' || exit 1
[ "$(openssl x509 -in "$crt" -noout -pubkey 2>/dev/null)" = "$(openssl pkey -in "$dir/anna.key" -pubout 2>/dev/null)" ] || exit 1
# Validity about 24 h (expirationSeconds 86400; the signer backdates notBefore by a few minutes).
nb=$(openssl x509 -in "$crt" -noout -startdate 2>/dev/null | cut -d= -f2-)
na=$(openssl x509 -in "$crt" -noout -enddate 2>/dev/null | cut -d= -f2-)
nbs=$(date -u -d "$nb" +%s 2>/dev/null) || exit 1
nas=$(date -u -d "$na" +%s 2>/dev/null) || exit 1
span=$((nas - nbs))
[ "$span" -ge 85800 ] && [ "$span" -le 90000 ] || exit 1
# The kube-controller-manager garbage-collects issued CSRs about 1 h after approval; if CSR anna still exists it must match.
json=$(kubectl --context "$ctx" get csr anna --ignore-not-found=true -o json 2>/dev/null) || exit 1
[ -z "$json" ] && exit 0
printf '%s' "$json" | jq -e '.spec.signerName == "kubernetes.io/kube-apiserver-client"
  and .spec.expirationSeconds == 86400
  and any((.spec.usages // [])[]; . == "client auth")
  and any((.status.conditions // [])[]; .type == "Approved" and .status == "True")
  and ((.status.certificate // "") != "")' >/dev/null 2>&1 || exit 1
printf '%s' "$json" | jq -r '.status.certificate' | base64 -d >"$tmp/csr.crt" 2>/dev/null || exit 1
[ "$(openssl x509 -in "$tmp/csr.crt" -noout -fingerprint -sha256 2>/dev/null)" = "$(openssl x509 -in "$crt" -noout -fingerprint -sha256 2>/dev/null)" ]
