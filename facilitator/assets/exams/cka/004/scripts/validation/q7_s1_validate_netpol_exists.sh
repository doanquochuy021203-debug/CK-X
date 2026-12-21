#!/bin/bash
set -e

# Q7 S1: Kiểm tra NetworkPolicy ns-isolation-policy tồn tại trong namespace netpol-isolation-ns

kubectl --context k3d-cluster get networkpolicy ns-isolation-policy -n netpol-isolation-ns || {
  echo "NetworkPolicy ns-isolation-policy not found in namespace netpol-isolation-ns"
  exit 1
}

# Kiểm tra policyTypes có Ingress
POLICY_TYPES=$(kubectl --context k3d-cluster get networkpolicy ns-isolation-policy -n netpol-isolation-ns -o jsonpath='{.spec.policyTypes}')
if ! echo "$POLICY_TYPES" | grep -q "Ingress"; then
  echo "NetworkPolicy ns-isolation-policy missing policyType 'Ingress'. Got: $POLICY_TYPES"
  exit 1
fi

echo "Q7 S1: NetworkPolicy ns-isolation-policy exists validation successful"
exit 0
