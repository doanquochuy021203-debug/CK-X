#!/bin/bash
set -e

# Q6 setup: Tạo deployment, service, và TLS secret cho Ingress TLS

kubectl --context k3d-cluster create namespace ingress-tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo deployment
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: secure-app
  namespace: ingress-tls-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: secure-app
  template:
    metadata:
      labels:
        app: secure-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

# Tạo service
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: secure-app-svc
  namespace: ingress-tls-ns
spec:
  selector:
    app: secure-app
  ports:
  - port: 80
    targetPort: 80
EOF

# Tạo TLS secret
mkdir -p /tmp/exam
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /tmp/exam/ingress-tls.key \
  -out /tmp/exam/ingress-tls.crt \
  -subj "/CN=secure.exam.local/O=exam" -addext "subjectAltName=DNS:secure.exam.local" 2>/dev/null || true

if [ -f /tmp/exam/ingress-tls.crt ] && [ -f /tmp/exam/ingress-tls.key ]; then
  kubectl --context k3d-cluster create secret tls ingress-tls-secret \
    --cert=/tmp/exam/ingress-tls.crt \
    --key=/tmp/exam/ingress-tls.key \
    -n ingress-tls-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -
fi

echo "Setup completed for Question 6"
exit 0
