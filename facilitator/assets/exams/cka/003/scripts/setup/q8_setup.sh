#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q8 Setup: Tạo thư mục cho kubeconfig output
mkdir -p /tmp/exam

echo "Setup completed for Question 8"
exit 0
