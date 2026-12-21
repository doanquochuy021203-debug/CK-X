#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q11 Setup: Không cần setup (candidate tạo namespace + pod)
# Xóa nếu đã tồn tại để bắt đầu sạch
kubectl delete namespace secure-ns --ignore-not-found=true

echo "Setup completed for Question 11"
exit 0
