#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

NS=secure-ns
kubectl get namespace "$NS" >/dev/null || { echo "Namespace $NS not found" >&2; exit 1; }

ENFORCE=$(kubectl get namespace "$NS" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}')
WARN=$(kubectl get namespace "$NS" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/warn}')
AUDIT=$(kubectl get namespace "$NS" -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/audit}')

[[ "$ENFORCE" == "baseline" ]] || { echo "Expected enforce=baseline, got '$ENFORCE'" >&2; exit 1; }
[[ "$WARN" == "restricted" ]] || { echo "Expected warn=restricted, got '$WARN'" >&2; exit 1; }
[[ "$AUDIT" == "restricted" ]] || { echo "Expected audit=restricted, got '$AUDIT'" >&2; exit 1; }

echo "Namespace $NS has all three Pod Security Admission labels - validation successful"
exit 0
