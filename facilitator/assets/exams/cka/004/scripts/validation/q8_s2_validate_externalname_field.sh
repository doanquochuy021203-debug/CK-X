#!/bin/bash
set -e

# Q8 S2: Kiểm tra Service external-db-svc có externalName = db.example.com

kubectl --context k3d-cluster get service external-db-svc -n external-ns || {
  echo "Service external-db-svc not found in namespace external-ns"
  exit 1
}

EXTERNAL_NAME=$(kubectl --context k3d-cluster get service external-db-svc -n external-ns -o jsonpath='{.spec.externalName}')
if [[ "$EXTERNAL_NAME" != "db.example.com" ]]; then
  echo "Service external-db-svc externalName incorrect. Expected 'db.example.com', got '$EXTERNAL_NAME'"
  exit 1
fi

echo "Q8 S2: Service externalName field validation successful"
exit 0
