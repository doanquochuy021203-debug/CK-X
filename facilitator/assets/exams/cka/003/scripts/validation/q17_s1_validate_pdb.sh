#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q17 S1: Kiểm tra PodDisruptionBudget web-pdb tồn tại trong pdb-ns
kubectl get poddisruptionbudget web-pdb -n pdb-ns || {
    echo "PodDisruptionBudget web-pdb not found in namespace pdb-ns"
    exit 1
}

echo "PodDisruptionBudget web-pdb exists in namespace pdb-ns - validation successful"
exit 0
