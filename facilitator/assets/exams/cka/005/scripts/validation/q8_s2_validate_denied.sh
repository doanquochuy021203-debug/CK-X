#!/usr/bin/env bash
set -u
sa=system:serviceaccount:rbac-lab:deploy-bot
kubectl --context cka-c1 auth can-i delete deployments -n rbac-lab --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i get secrets -n rbac-lab --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i create deployments -n default --as="$sa" 2>/dev/null | grep -qx no || exit 1
kubectl --context cka-c1 auth can-i delete nodes --as="$sa" 2>/dev/null | grep -qx no
