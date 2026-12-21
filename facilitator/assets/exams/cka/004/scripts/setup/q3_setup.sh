#!/bin/bash
set -e

# Q3 setup: Tạo namespace tls-ns và thư mục /tmp/exam

kubectl --context k3d-cluster create namespace tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

mkdir -p /tmp/exam

echo "Setup completed for Question 3"
exit 0
