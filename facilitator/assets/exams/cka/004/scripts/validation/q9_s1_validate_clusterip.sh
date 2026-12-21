#!/bin/bash
set -e

# Q9 S1: Kiểm tra Service backend-svc có ClusterIP không phải None, port 8080 → targetPort 80

kubectl --context k3d-cluster get service backend-svc -n connectivity-ns || {
  echo "Service backend-svc not found in namespace connectivity-ns"
  exit 1
}

CLUSTER_IP=$(kubectl --context k3d-cluster get service backend-svc -n connectivity-ns -o jsonpath='{.spec.clusterIP}')
if [[ "$CLUSTER_IP" == "None" ]] || [[ -z "$CLUSTER_IP" ]]; then
  echo "Service backend-svc ClusterIP is None or empty. Got: $CLUSTER_IP"
  exit 1
fi

SVC_PORT=$(kubectl --context k3d-cluster get service backend-svc -n connectivity-ns -o jsonpath='{.spec.ports[0].port}')
TARGET_PORT=$(kubectl --context k3d-cluster get service backend-svc -n connectivity-ns -o jsonpath='{.spec.ports[0].targetPort}')
if [[ "$SVC_PORT" != "8080" ]] || [[ "$TARGET_PORT" != "80" ]]; then
  echo "Service backend-svc must map port 8080 to targetPort 80. Got: $SVC_PORT -> $TARGET_PORT"
  exit 1
fi

echo "Q9 S1: Service backend-svc ClusterIP validation successful (IP: $CLUSTER_IP)"
exit 0
