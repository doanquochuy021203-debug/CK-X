#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q14 S1: Kiểm tra service lb-service có type=LoadBalancer
kubectl get service lb-service -n lb-ns || {
    echo "Service lb-service not found in namespace lb-ns"
    exit 1
}

SVC_TYPE=$(kubectl get service lb-service -n lb-ns -o jsonpath='{.spec.type}')
if [[ "$SVC_TYPE" != "LoadBalancer" ]]; then
    echo "Service lb-service has wrong type. Expected 'LoadBalancer', got '$SVC_TYPE'"
    exit 1
fi

echo "Service lb-service exists with type=LoadBalancer - validation successful"
exit 0
