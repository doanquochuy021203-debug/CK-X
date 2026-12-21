#!/bin/bash
kubectl() { command kubectl --context k3d-cluster "$@"; }
set -e

# Q12 Setup: Create 2 deployments + services for path-based Ingress routing
# Serve /app1/ and /app2/ directly so Traefik prefix routing returns HTTP 200 without StripPrefix
kubectl create namespace ingress-ns --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app1-deploy
  namespace: ingress-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app1
  template:
    metadata:
      labels:
        app: app1
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        command: ["/bin/sh", "-c", "mkdir -p /usr/share/nginx/html/app1 && echo app1-ok > /usr/share/nginx/html/app1/index.html && exec nginx -g 'daemon off;'"]
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: app1-svc
  namespace: ingress-ns
spec:
  selector:
    app: app1
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app2-deploy
  namespace: ingress-ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: app2
  template:
    metadata:
      labels:
        app: app2
    spec:
      containers:
      - name: nginx
        image: nginx:1.25
        command: ["/bin/sh", "-c", "mkdir -p /usr/share/nginx/html/app2 && echo app2-ok > /usr/share/nginx/html/app2/index.html && exec nginx -g 'daemon off;'"]
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: app2-svc
  namespace: ingress-ns
spec:
  selector:
    app: app2
  ports:
  - port: 80
    targetPort: 80
EOF

echo "Setup completed for Question 12"
exit 0
