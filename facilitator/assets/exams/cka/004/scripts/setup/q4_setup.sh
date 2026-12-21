#!/bin/bash
set -e

# Q4 setup: Tạo namespace tls-ns (nếu chưa có) và tạo sẵn TLS secret cho Q4
# Thí sinh có thể dùng secret từ Q3 hoặc secret được tạo sẵn ở đây

kubectl --context k3d-cluster create namespace tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo TLS secret nếu chưa có (phòng trường hợp thí sinh bỏ qua Q3)
if ! kubectl --context k3d-cluster get secret exam-tls -n tls-ns &>/dev/null; then
  mkdir -p /tmp/exam
  openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /tmp/exam/tls.key \
    -out /tmp/exam/tls.crt \
    -subj "/CN=exam.local/O=exam" 2>/dev/null || true

  if [ -f /tmp/exam/tls.crt ] && [ -f /tmp/exam/tls.key ]; then
    kubectl --context k3d-cluster create secret tls exam-tls \
      --cert=/tmp/exam/tls.crt \
      --key=/tmp/exam/tls.key \
      -n tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -
  fi
fi

echo "Setup completed for Question 4"
exit 0
