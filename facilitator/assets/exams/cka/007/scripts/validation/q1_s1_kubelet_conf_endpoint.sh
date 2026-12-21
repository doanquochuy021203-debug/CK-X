#!/usr/bin/env bash
set -u
ctx=cka-c3
# kubelet.conf on cka-c3-worker must use the HA control-plane endpoint again, be otherwise unchanged
# (compared with the backup taken before the fault), and the kubelet must still use its original client certificate
# (no re-join, no re-issued certificate).
want=$(kubectl --context "$ctx" --request-timeout=10s -n kube-system get configmap ckx-q1 -o jsonpath='{.data.fingerprint}' 2>/dev/null)
[ -n "$want" ] || { echo 'reference fingerprint (kube-system/ckx-q1) is missing' >&2; exit 1; }
out=$(ckx-node cka-c3-worker <<'NODE'
set -u
orig=/etc/kubernetes/.ckx-orig/kubelet.conf
conf=/etc/kubernetes/kubelet.conf
[ -f "$orig" ] && [ -f "$conf" ] || { echo 'kubelet.conf or its backup is missing' >&2; exit 1; }
[ "$(grep -c '^[[:space:]]*server:' "$conf")" = 1 ] || { echo 'expected exactly one server line' >&2; exit 1; }
server=$(sed -n 's/^[[:space:]]*server:[[:space:]]*//p' "$conf" | tr -d "\"' \t\r")
[ "$server" = https://cka-c3-external-load-balancer:6443 ] || { echo "kubelet.conf server is $server" >&2; exit 1; }
strip() { grep -v '^[[:space:]]*server:' "$1" | sed 's/[[:space:]]*$//' | sed '/^$/d'; }
[ "$(strip "$orig")" = "$(strip "$conf")" ] || { echo 'other kubelet.conf settings (user, certificate, CA) were changed' >&2; exit 1; }
cert=$(sed -n 's/^[[:space:]]*client-certificate:[[:space:]]*//p' "$conf" | head -n 1 | tr -d "\"' \r")
if [ -n "$cert" ]; then
  fp=$(openssl x509 -in "$cert" -noout -fingerprint -sha256 2>/dev/null | sed 's/^.*=//')
else
  fp=$(sed -n 's/^[[:space:]]*client-certificate-data:[[:space:]]*//p' "$conf" | head -n 1 | base64 -d 2>/dev/null \
    | openssl x509 -noout -fingerprint -sha256 2>/dev/null | sed 's/^.*=//')
fi
[ -n "$fp" ] || { echo 'cannot read the kubelet client certificate' >&2; exit 1; }
echo "fp=$fp"
NODE
) || exit 1
got=$(printf '%s\n' "$out" | sed -n 's/^fp=//p' | tail -n 1 | tr -d '\r[:space:]')
[ "$got" = "$want" ] || { echo "kubelet client certificate changed: $got (expected $want)" >&2; exit 1; }
exit 0
