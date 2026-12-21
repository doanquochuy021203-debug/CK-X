#!/usr/bin/env bash
set -u
sa=system:serviceaccount:rbac-lab:deploy-bot
kubectl --context cka-c1 auth can-i create deployments -n rbac-lab --as="$sa" 2>/dev/null | grep -qx yes || exit 1
kubectl --context cka-c1 auth can-i list nodes --as="$sa" 2>/dev/null | grep -qx yes
