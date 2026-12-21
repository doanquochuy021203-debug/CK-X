#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q17 S2: Kiểm tra PDB có minAvailable=2 và selector app=web-app
kubectl get poddisruptionbudget web-pdb -n pdb-ns || {
    echo "PodDisruptionBudget web-pdb not found in namespace pdb-ns"
    exit 1
}

MIN_AVAILABLE=$(kubectl get poddisruptionbudget web-pdb -n pdb-ns -o jsonpath='{.spec.minAvailable}')
if [[ "$MIN_AVAILABLE" != "2" ]]; then
    echo "PDB web-pdb has wrong minAvailable. Expected '2', got '$MIN_AVAILABLE'"
    exit 1
fi

SELECTOR=$(kubectl get poddisruptionbudget web-pdb -n pdb-ns -o jsonpath='{.spec.selector.matchLabels.app}')
if [[ "$SELECTOR" != "web-app" ]]; then
    echo "PDB web-pdb has wrong selector. Expected 'web-app', got '$SELECTOR'"
    exit 1
fi

echo "PDB web-pdb has minAvailable=2 and correct selector app=web-app - validation successful"
exit 0
