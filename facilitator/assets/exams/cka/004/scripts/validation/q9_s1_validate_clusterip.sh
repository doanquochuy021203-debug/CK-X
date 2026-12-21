#!/bin/bash
set -e

# Q9 S1: Kiểm tra Service backend-svc có ClusterIP không phải None

kubectl --context k3d-cluster get service backend-svc -n connectivity-ns || {
  echo "Service backend-svc not found in namespace connectivity-ns"
  exit 1
}

CLUSTER_IP=$(kubectl --context k3d-cluster get service backend-svc -n connectivity-ns -o jsonpath='{.spec.clusterIP}')
if [[ "$CLUSTER_IP" == "None" ]] || [[ -z "$CLUSTER_IP" ]]; then
  echo "Service backend-svc ClusterIP is None or empty. Got: $CLUSTER_IP"
  exit 1
fi

echo "Q9 S1: Service backend-svc ClusterIP validation successful (IP: $CLUSTER_IP)"
exit 0
