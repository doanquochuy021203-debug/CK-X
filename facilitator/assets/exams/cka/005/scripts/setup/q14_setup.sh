#!/usr/bin/env bash
set -u
mkdir -p /home/candidate/exam/14
kubectl --context cka-c1 create namespace ing-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n ing-lab delete ingress store --ignore-not-found=true
kubectl --context cka-c1 -n ing-lab delete service shop --ignore-not-found=true
kubectl --context cka-c1 apply -f - <<'EOF'
apiVersion: v1
kind: ConfigMap
metadata: {name: shop-conf, namespace: ing-lab}
data:
  default.conf: |
    server {
        listen 80;
        location / {
            default_type text/plain;
            return 200 "shop\n";
        }
    }
---
apiVersion: v1
kind: ConfigMap
metadata: {name: blog-conf, namespace: ing-lab}
data:
  default.conf: |
    server {
        listen 80;
        location / {
            default_type text/plain;
            return 200 "blog\n";
        }
    }
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: shop, namespace: ing-lab}
spec:
  replicas: 1
  selector:
    matchLabels: {app: shop}
  template:
    metadata:
      labels: {app: shop}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
        volumeMounts: [{name: conf, mountPath: /etc/nginx/conf.d/default.conf, subPath: default.conf}]
      volumes: [{name: conf, configMap: {name: shop-conf}}]
---
apiVersion: v1
kind: Service
metadata: {name: shop, namespace: ing-lab}
spec:
  selector: {app: shop}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: blog, namespace: ing-lab}
spec:
  replicas: 1
  selector:
    matchLabels: {app: blog}
  template:
    metadata:
      labels: {app: blog}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
        volumeMounts: [{name: conf, mountPath: /etc/nginx/conf.d/default.conf, subPath: default.conf}]
      volumes: [{name: conf, configMap: {name: blog-conf}}]
---
apiVersion: v1
kind: Service
metadata: {name: blog, namespace: ing-lab}
spec:
  selector: {app: blog}
  ports: [{port: 80, targetPort: 80}]
EOF
exit 0
