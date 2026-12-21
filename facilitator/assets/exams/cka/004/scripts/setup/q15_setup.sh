#!/bin/bash
set -e

# Q15 setup: Tạo Ingress với serviceName sai, cùng service đúng để thí sinh sửa

kubectl --context k3d-cluster create namespace ingress-fix-ns --dry-run=client -o yaml | kubectl --context k3d-cluster apply -f -

# Tạo service và deployment đúng
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: correct-app
  namespace: ingress-fix-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: correct-app
  template:
    metadata:
      labels:
        app: correct-app
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        ports:
        - containerPort: 80
EOF

kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: correct-app-svc
  namespace: ingress-fix-ns
spec:
  selector:
    app: correct-app
  ports:
  - port: 80
    targetPort: 80
EOF

# Tạo Ingress với serviceName SAI
kubectl --context k3d-cluster apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: broken-ingress
  namespace: ingress-fix-ns
spec:
  ingressClassName: traefik
  rules:
  - host: app.exam.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: wrong-app-svc
            port:
              number: 8080
EOF

echo "Setup completed for Question 15"
exit 0
