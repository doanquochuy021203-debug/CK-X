#!/usr/bin/env bash
set -u
mkdir -p /home/candidate/exam/13
kubectl --context cka-c1 create namespace gw-lab --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n gw-lab delete httproute app-route --ignore-not-found=true
kubectl --context cka-c1 -n gw-lab delete gateway main-gw --ignore-not-found=true
kubectl --context cka-c1 -n gw-lab create configmap app-v1-page --from-literal=index.html=v1 --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 -n gw-lab create configmap app-v2-page --from-literal=index.html=v2 --dry-run=client -o yaml | kubectl --context cka-c1 apply -f -
kubectl --context cka-c1 apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: app-v1
  namespace: gw-lab
spec:
  replicas: 1
  selector:
    matchLabels: {app: app-v1}
  template:
    metadata:
      labels: {app: app-v1}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
        volumeMounts: [{name: page, mountPath: /usr/share/nginx/html/index.html, subPath: index.html}]
      volumes: [{name: page, configMap: {name: app-v1-page}}]
---
apiVersion: v1
kind: Service
metadata: {name: app-v1, namespace: gw-lab}
spec:
  selector: {app: app-v1}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: app-v2, namespace: gw-lab}
spec:
  replicas: 1
  selector:
    matchLabels: {app: app-v2}
  template:
    metadata:
      labels: {app: app-v2}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports: [{containerPort: 80}]
        volumeMounts: [{name: page, mountPath: /usr/share/nginx/html/index.html, subPath: index.html}]
      volumes: [{name: page, configMap: {name: app-v2-page}}]
---
apiVersion: v1
kind: Service
metadata: {name: app-v2, namespace: gw-lab}
spec:
  selector: {app: app-v2}
  ports: [{port: 80, targetPort: 80}]
EOF
exit 0
