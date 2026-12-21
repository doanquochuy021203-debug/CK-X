#!/bin/bash
set -e

# Q20 setup: Tạo namespace rwx-ns — thí sinh tự tạo PV, PVC, và 2 pods

kubectl --context k3d-cluster create namespace rwx-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo thư mục hostPath trên host
mkdir -p /tmp/shared-pv-data

echo "Setup completed for Question 20"
exit 0
