#!/usr/bin/env bash
set -u
# Same kubeconfig: positive checks first (need the Role/RoleBinding), then the denials.
ns=ci
kc=/home/candidate/exam/8/deployer.kubeconfig
[ -s "$kc" ] || { echo "$kc missing" >&2; exit 1; }
can() { timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s auth can-i "$@" -n "$ns" 2>/dev/null; }
can patch configmap/app-config | grep -qx yes || { echo 'patch configmap/app-config is not allowed' >&2; exit 1; }
can get configmap/app-config | grep -qx yes || { echo 'get configmap/app-config is not allowed' >&2; exit 1; }
can update configmap/app-config | grep -qx yes || { echo 'update configmap/app-config is not allowed' >&2; exit 1; }
# A real read of other-config must be rejected by authorization (Forbidden), not by a connection error.
out=$(timeout 20 kubectl --kubeconfig "$kc" --request-timeout=10s -n "$ns" get configmap other-config 2>&1) && { echo 'get other-config succeeded' >&2; exit 1; }
printf '%s' "$out" | grep -qi forbidden || { echo "get other-config failed without Forbidden: $out" >&2; exit 1; }
# Never really delete: ask the API.
can delete configmap/app-config | grep -qx no || { echo 'delete configmap/app-config is allowed' >&2; exit 1; }
can list configmaps | grep -qx no || { echo 'list configmaps is allowed' >&2; exit 1; }
exit 0
