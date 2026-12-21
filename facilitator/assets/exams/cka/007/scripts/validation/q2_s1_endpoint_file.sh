#!/usr/bin/env bash
set -u
file=/home/candidate/exam/2/endpoint.txt
[ -s "$file" ] || { echo "$file is missing or empty" >&2; exit 1; }
[ "$(grep -c '[^[:space:]]' "$file")" = 1 ] || { echo "$file must contain exactly one line" >&2; exit 1; }
got=$(tr -d '[:space:]' < "$file")
want=$(kubectl --context cka-c3 --request-timeout=10s -n kube-system get configmap kubeadm-config -o jsonpath='{.data.ClusterConfiguration}' 2>/dev/null \
  | sed -n 's/^[[:space:]]*controlPlaneEndpoint:[[:space:]]*//p' | head -n 1 | tr -d "\"' \t\r")
[ -n "$want" ] || { echo 'cannot read controlPlaneEndpoint from kube-system/kubeadm-config' >&2; exit 1; }
[ "$got" = "$want" ] || { echo "endpoint.txt contains '$got', expected '$want'" >&2; exit 1; }
exit 0
