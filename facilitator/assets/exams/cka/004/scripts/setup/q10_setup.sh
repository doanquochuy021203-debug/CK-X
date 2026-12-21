#!/bin/bash
set -e

# Q10 setup: Tạo namespace secret-ns — thí sinh tự tạo Secret và Pod

kubectl --context k3d-cluster create namespace secret-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 10"
exit 0
