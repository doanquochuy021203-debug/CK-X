#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q10 Setup: Create namespace rbac-sa and distinct ClusterRole sa-node-viewer
# (avoids colliding with Q9's node-viewer ClusterRole)
kubectl create namespace rbac-sa --dry-run=client -o yaml | kubectl apply -f -
kubectl delete clusterrolebinding cluster-reader-sa-binding --ignore-not-found=true
kubectl delete clusterrole sa-node-viewer --ignore-not-found=true
kubectl delete serviceaccount cluster-reader-sa -n rbac-sa --ignore-not-found=true
kubectl create clusterrole sa-node-viewer --verb=get,list,watch --resource=nodes

echo "Setup completed for Question 10"
exit 0
