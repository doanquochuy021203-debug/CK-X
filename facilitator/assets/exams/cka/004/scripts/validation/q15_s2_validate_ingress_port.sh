#!/bin/bash
set -e

# Q15 S2: Kiểm tra Ingress broken-ingress backend port = 80

kubectl --context k3d-cluster get ingress broken-ingress -n ingress-fix-ns || {
  echo "Ingress broken-ingress not found in namespace ingress-fix-ns"
  exit 1
}

BACKEND_PORT=$(kubectl --context k3d-cluster get ingress broken-ingress -n ingress-fix-ns -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.port.number}')
if [[ "$BACKEND_PORT" != "80" ]]; then
  echo "Ingress backend port incorrect. Expected '80', got '$BACKEND_PORT'"
  exit 1
fi

echo "Q15 S2: Ingress broken-ingress backend port validation successful"
exit 0
