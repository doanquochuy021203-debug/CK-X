#!/bin/bash
set -e

# Q4 setup: Tạo namespace tls-ns (nếu chưa có) và tạo sẵn TLS secret pod-tls cho Q4

kubectl --context k3d-cluster create namespace tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo cert tạm (CN=pod.exam.local), xóa thư mục tạm sau khi xong; idempotent, không đụng exam-tls hay /tmp/exam
tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout "$tmp_dir/tls.key" \
  -out "$tmp_dir/tls.crt" \
  -subj "/CN=pod.exam.local"
kubectl --context k3d-cluster create secret tls pod-tls \
  --cert="$tmp_dir/tls.crt" \
  --key="$tmp_dir/tls.key" \
  -n tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

echo "Setup completed for Question 4"
exit 0
