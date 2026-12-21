#!/bin/bash
set -e

# Q8 setup: Tạo namespace external-ns — thí sinh tự tạo ExternalName service

kubectl --context k3d-cluster create namespace external-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 8"
exit 0
