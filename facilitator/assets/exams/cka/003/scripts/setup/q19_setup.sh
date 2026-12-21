#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e
kubectl create namespace storage-retain --dry-run=client -o yaml | kubectl apply -f -
