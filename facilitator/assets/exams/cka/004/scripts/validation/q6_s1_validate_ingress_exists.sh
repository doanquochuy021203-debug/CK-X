#!/bin/bash
set -e

# Q6 S1: Kiểm tra Ingress secure-ingress tồn tại trong namespace ingress-tls-ns

kubectl --context k3d-cluster get ingress secure-ingress -n ingress-tls-ns || {
  echo "Ingress secure-ingress not found in namespace ingress-tls-ns"
  exit 1
}

# Kiểm tra host
HOST=$(kubectl --context k3d-cluster get ingress secure-ingress -n ingress-tls-ns -o jsonpath='{.spec.rules[0].host}')
if [[ "$HOST" != "secure.exam.local" ]]; then
  echo "Ingress host incorrect. Expected 'secure.exam.local', got '$HOST'"
  exit 1
fi

echo "Q6 S1: Ingress secure-ingress exists validation successful"
exit 0
