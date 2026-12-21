#!/bin/bash
set -e

# Q12 setup: Tạo namespace sidecar-ns — thí sinh tự tạo Pod với sidecar

kubectl --context k3d-cluster create namespace sidecar-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 12"
exit 0
