#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q5 Setup: Sửa ConfigMap coredns thành config lỗi
# Lưu backup Corefile hiện tại

# Tạo Corefile hỏng (thiếu kubernetes plugin và dấu ngoặc không hợp lệ)
kubectl patch configmap coredns -n kube-system --type merge -p '{
  "data": {
    "Corefile": ".:53 {\n    errors\n    INVALID_PLUGIN_SYNTAX_HERE\n    forward . /etc/resolv.conf\n}\n"
  }
}'

# Restart CoreDNS để apply config lỗi
kubectl rollout restart deployment coredns -n kube-system || true

echo "Setup completed for Question 5"
exit 0
