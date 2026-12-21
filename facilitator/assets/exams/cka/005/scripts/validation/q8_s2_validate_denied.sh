#!/usr/bin/env bash
set -u
sa=system:serviceaccount:rbac-lab:deploy-bot
# Without any binding every check below is already "no", so the denials only count once the
# ServiceAccount exists and has received its granted permissions.
kubectl --context cka-c1 -n rbac-lab get serviceaccount deploy-bot >/dev/null 2>&1 || exit 1
kubectl --context cka-c1 auth can-i create deployments -n rbac-lab --as="$sa" 2>/dev/null | grep -qx yes || exit 1
kubectl --context cka-c1 auth can-i list nodes --as="$sa" 2>/dev/null | grep -qx yes || exit 1
kubectl --context cka-c1 auth can-i delete deployments -n rbac-lab --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i get secrets -n rbac-lab --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i create deployments -n default --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i delete nodes --as="$sa" 2>/dev/null | grep -qx no
