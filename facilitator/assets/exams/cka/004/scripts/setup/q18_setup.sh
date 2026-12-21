#!/bin/bash
set -e

# Q18 setup: Tạo NetworkPolicy chặn toàn bộ egress (sai) để thí sinh sửa

kubectl --context k3d-cluster create namespace egress-fix-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-app
  namespace: egress-fix-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
EOF

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: egress-target
  namespace: egress-fix-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: egress-target
  template:
    metadata:
      labels:
        app: egress-target
    spec:
      containers:
      - name: server
        image: busybox:1.35
        command: ["/bin/sh", "-c", "mkdir -p /www && echo ok > /www/index.html && httpd -p 80 -h /www && exec httpd -f -p 8080 -h /www"]
        ports:
        - name: http
          containerPort: 80
        - name: denied
          containerPort: 8080
EOF
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: egress-target-svc
  namespace: egress-fix-ns
spec:
  selector:
    app: egress-target
  ports:
  - name: allowed-http
    port: 80
    targetPort: 80
  - name: denied-port
    port: 8080
    targetPort: 8080
EOF

# Tạo NetworkPolicy chặn TẤT CẢ egress (sai — chặn cả DNS)
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: broken-egress-policy
  namespace: egress-fix-ns
spec:
  podSelector:
    matchLabels:
      app: web-app
  policyTypes:
  - Egress
  egress: []
EOF

echo "Setup completed for Question 18"
exit 0
