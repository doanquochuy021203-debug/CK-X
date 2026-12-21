#!/bin/bash
set -e

# Q5 setup: Tạo namespace sa-rbac-ns — thí sinh tự tạo SA, Role, RoleBinding, Pod

kubectl --context k3d-cluster create namespace sa-rbac-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 5"
exit 0
