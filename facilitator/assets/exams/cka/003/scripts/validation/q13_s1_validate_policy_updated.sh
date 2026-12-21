#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q13 S1: Kiểm tra NetworkPolicy broken-netpol đã được cập nhật để cho phép backend→frontend
kubectl get networkpolicy broken-netpol -n netpol-ns || {
    echo "NetworkPolicy broken-netpol not found in namespace netpol-ns"
    exit 1
}

# Kiểm tra có ingress rules (không còn rỗng)
INGRESS_RULES=$(kubectl get networkpolicy broken-netpol -n netpol-ns -o jsonpath='{.spec.ingress}')
if [[ -z "$INGRESS_RULES" ]] || [[ "$INGRESS_RULES" == "[]" ]] || [[ "$INGRESS_RULES" == "null" ]]; then
    echo "NetworkPolicy broken-netpol still has empty ingress rules (blocks all traffic)"
    exit 1
fi

# Kiểm tra có from podSelector cho backend
FROM_SELECTOR=$(kubectl get networkpolicy broken-netpol -n netpol-ns -o jsonpath='{.spec.ingress[0].from}')
if [[ -z "$FROM_SELECTOR" ]] || [[ "$FROM_SELECTOR" == "null" ]]; then
    echo "NetworkPolicy broken-netpol has no 'from' rules in ingress"
    exit 1
fi

echo "NetworkPolicy broken-netpol has ingress rules allowing traffic - validation successful"
exit 0
