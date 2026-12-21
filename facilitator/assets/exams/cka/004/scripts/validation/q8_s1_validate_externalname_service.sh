#!/bin/bash
set -e

# Q8 S1: Kiểm tra Service external-db-svc tồn tại với type ExternalName

kubectl --context k3d-cluster get service external-db-svc -n external-ns || {
  echo "Service external-db-svc not found in namespace external-ns"
  exit 1
}

SERVICE_TYPE=$(kubectl --context k3d-cluster get service external-db-svc -n external-ns -o jsonpath='{.spec.type}')
if [[ "$SERVICE_TYPE" != "ExternalName" ]]; then
  echo "Service external-db-svc has incorrect type. Expected 'ExternalName', got '$SERVICE_TYPE'"
  exit 1
fi

echo "Q8 S1: Service external-db-svc type ExternalName validation successful"
exit 0
