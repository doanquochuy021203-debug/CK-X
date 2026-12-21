#!/bin/bash
set -e

# Q19 setup: Tạo namespace secret-env-ns — thí sinh tự tạo Secret và Pod với envFrom

kubectl --context k3d-cluster create namespace secret-env-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 19"
exit 0
