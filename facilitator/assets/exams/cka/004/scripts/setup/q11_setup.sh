#!/bin/bash
set -e

# Q11 setup: Tạo namespace init-ns — thí sinh tự tạo Pod với init container

kubectl --context k3d-cluster create namespace init-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 11"
exit 0
