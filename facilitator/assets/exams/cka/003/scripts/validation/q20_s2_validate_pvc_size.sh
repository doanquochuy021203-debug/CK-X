#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e
PHASE=$(kubectl get pvc expand-pvc -n storage-expand -o jsonpath='{.status.phase}')
SIZE=$(kubectl get pvc expand-pvc -n storage-expand -o jsonpath='{.spec.resources.requests.storage}')
[[ "$PHASE" == Bound && "$SIZE" == 2Gi ]]
