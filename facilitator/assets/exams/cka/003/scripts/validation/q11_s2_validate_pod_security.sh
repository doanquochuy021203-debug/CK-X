#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q11 S2: Verify pod security-pod exists, is Running, and complies with baseline policy
kubectl get pod security-pod -n secure-ns >/dev/null || {
    echo "Pod security-pod not found in namespace secure-ns" >&2
    exit 1
}

POD_STATUS=$(kubectl get pod security-pod -n secure-ns -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')
if [[ "$POD_STATUS" != "True" ]]; then
    echo "Pod security-pod is not Ready. Ready condition: $POD_STATUS" >&2
    exit 1
fi

PRIVILEGED=$(kubectl get pod security-pod -n secure-ns -o jsonpath='{.spec.containers[0].securityContext.privileged}' 2>/dev/null || echo "false")
if [[ "$PRIVILEGED" == "true" ]]; then
    echo "Pod security-pod is running as privileged, which violates baseline policy" >&2
    exit 1
fi

HOST_NETWORK=$(kubectl get pod security-pod -n secure-ns -o jsonpath='{.spec.hostNetwork}')
HOST_PID=$(kubectl get pod security-pod -n secure-ns -o jsonpath='{.spec.hostPID}')
if [[ "$HOST_NETWORK" == "true" || "$HOST_PID" == "true" ]]; then
    echo "Pod security-pod violates baseline policy (hostNetwork='$HOST_NETWORK', hostPID='$HOST_PID')" >&2
    exit 1
fi

echo "Pod security-pod is Running in secure-ns and complies with baseline policy - validation successful"
exit 0
