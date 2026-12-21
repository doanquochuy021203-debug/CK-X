#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q12 S1: Kiểm tra Ingress multi-path-ingress tồn tại trong ingress-ns
kubectl get ingress multi-path-ingress -n ingress-ns || {
    echo "Ingress multi-path-ingress not found in namespace ingress-ns"
    exit 1
}

# Kiểm tra ingressClassName = traefik
INGRESS_CLASS=$(kubectl get ingress multi-path-ingress -n ingress-ns -o jsonpath='{.spec.ingressClassName}')
if [[ "$INGRESS_CLASS" != "traefik" ]]; then
    echo "Ingress has wrong ingressClassName. Expected 'traefik', got '$INGRESS_CLASS'"
    exit 1
fi

echo "Ingress multi-path-ingress exists with ingressClassName=traefik - validation successful"
exit 0
