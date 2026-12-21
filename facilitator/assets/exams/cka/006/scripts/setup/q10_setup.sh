#!/usr/bin/env bash
set -u
ctx=cka-c2
k() { kubectl --context "$ctx" "$@"; }
# Bootstrap tokens are left alone on purpose (Q6 owns token cleanup).
k -n kube-system delete secret kubeadm-certs --ignore-not-found=true >/dev/null || exit 1
# Record when this setup ran (API server clock) for the "Secret uploaded after setup" check.
k -n kube-system delete configmap ckx-q10 --ignore-not-found=true >/dev/null || exit 1
k -n kube-system create configmap ckx-q10 --from-literal=setupEpoch="$(date +%s)" >/dev/null || exit 1
mkdir -p /home/candidate/exam/10 || exit 1
rm -f /home/candidate/exam/10/cp-join.sh
exit 0
