#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q5 S1: Kiểm tra CoreDNS pods đang Running
RUNNING=$(kubectl get pods -n kube-system -l k8s-app=kube-dns -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | awk '$0=="True"{n++} END{print n+0}')

if [[ "$RUNNING" -lt 1 ]]; then
    echo "No CoreDNS pods are Running. DNS may be broken. Running count: $RUNNING"
    exit 1
fi

echo "CoreDNS has $RUNNING running pod(s) - validation successful"
exit 0
