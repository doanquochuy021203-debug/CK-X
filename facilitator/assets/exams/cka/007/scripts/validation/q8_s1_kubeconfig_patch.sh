#!/usr/bin/env bash
set -u
# deployer.kubeconfig (its current context) authenticates as ServiceAccount ci/deployer and can annotate ConfigMap app-config.
ctx=cka-c1
ns=ci
kc=/home/candidate/exam/8/deployer.kubeconfig
[ -s "$kc" ] || { echo "$kc missing" >&2; exit 1; }
[ -n "$(kubectl config --kubeconfig "$kc" current-context 2>/dev/null)" ] || { echo 'no current context in the kubeconfig' >&2; exit 1; }
who=$(timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s auth whoami -o jsonpath='{.status.userInfo.username}' 2>/dev/null) || who=
[ "$who" = system:serviceaccount:ci:deployer ] || { echo "kubeconfig authenticates as '$who'" >&2; exit 1; }
val="probe-$$-$RANDOM"
timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s -n "$ns" annotate configmap app-config "ckx.io/probe=$val" --overwrite >/dev/null 2>&1 || { echo 'annotate app-config with the kubeconfig failed' >&2; exit 1; }
got=$(kubectl --context "$ctx" -n "$ns" get configmap app-config -o jsonpath='{.metadata.annotations.ckx\.io/probe}' 2>/dev/null) || got=
# Remove the probe annotation again with admin rights (harmless either way).
kubectl --context "$ctx" -n "$ns" annotate configmap app-config ckx.io/probe- >/dev/null 2>&1 || true
[ "$got" = "$val" ]
