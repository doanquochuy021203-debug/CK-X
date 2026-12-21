#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q14 S2: Kiểm tra service selector khớp với deployment pods (app=lb-app)
kubectl get service lb-service -n lb-ns || {
    echo "Service lb-service not found in namespace lb-ns"
    exit 1
}

SELECTOR=$(kubectl get service lb-service -n lb-ns -o jsonpath='{.spec.selector.app}')
if [[ "$SELECTOR" != "lb-app" ]]; then
    echo "Service lb-service selector incorrect. Expected 'lb-app', got '$SELECTOR'"
    exit 1
fi

echo "Service lb-service has correct selector app=lb-app - validation successful"
exit 0
